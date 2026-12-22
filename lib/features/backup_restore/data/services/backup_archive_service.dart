import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v3.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';

import '../../domain/entities/backup_manifest.dart';
import '../../domain/entities/backup_preview_summary.dart';

/// Generated archive payload ready for SAF export.
class BuiltBackupArchive {
  const BuiltBackupArchive({
    required this.fileName,
    required this.bytes,
    required this.createdAt,
    required this.documentCount,
  });

  final String fileName;
  final Uint8List bytes;
  final DateTime createdAt;
  final int documentCount;
}

/// Handles `.ssmsbackup` archive creation (`PRAGMA wal_checkpoint(TRUNCATE)` +
/// `VACUUM INTO` + SHA-256 manifest) and ADR-005 staged verify-before-swap
/// restore.
class BackupArchiveService {
  BackupArchiveService({
    required this._appDatabase,
    required this._appPaths,
    required this._clock,
    this.appVersion = '0.1.0+1',
  });

  static const String _lastBackupAtKey = 'last_backup_at';

  final AppDatabase _appDatabase;
  final AppPaths _appPaths;
  final Clock _clock;
  final String appVersion;

  /// Exports a consistent SQLite snapshot and `documents/` files into a
  /// `.ssmsbackup` ZIP archive.
  Future<BuiltBackupArchive> buildBackupArchive() async {
    final now = _clock.now().toLocal();
    final stagingDir = await Directory.systemTemp.createTemp(
      'ssms_backup_export_',
    );

    try {
      final db = await _appDatabase.database;
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');

      final stagedDbPath = p.join(
        stagingDir.path,
        BackupManifest.databaseEntryPath,
      );
      final escapedPath = stagedDbPath.replaceAll("'", "''");
      await db.execute("VACUUM INTO '$escapedPath';");

      final stagedDbFile = File(stagedDbPath);
      if (!stagedDbFile.existsSync()) {
        throw const UnexpectedFailure();
      }
      final dbBytes = await stagedDbFile.readAsBytes();
      final dbDigest = BackupFileDigest(
        path: BackupManifest.databaseEntryPath,
        sha256: _sha256Hex(dbBytes),
        sizeBytes: dbBytes.length,
      );

      final archive = Archive();
      archive.addFile(
        ArchiveFile(BackupManifest.databaseEntryPath, dbBytes.length, dbBytes),
      );

      final documentDigests = <BackupFileDigest>[];
      final docsDir = Directory(_appPaths.documentsDirectoryPath);
      if (docsDir.existsSync()) {
        final files =
            docsDir
                .listSync(recursive: true, followLinks: false)
                .whereType<File>()
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));

        for (final file in files) {
          final relNative = p.relative(file.path, from: docsDir.path);
          final relSegments = p.split(relNative);
          final entryPath = p.posix.joinAll(<String>[
            AppPaths.documentsFolderName,
            ...relSegments,
          ]);
          final fileBytes = await file.readAsBytes();
          documentDigests.add(
            BackupFileDigest(
              path: entryPath,
              sha256: _sha256Hex(fileBytes),
              sizeBytes: fileBytes.length,
            ),
          );
          archive.addFile(ArchiveFile(entryPath, fileBytes.length, fileBytes));
        }
      }

      final manifest = BackupManifest(
        backupFormatVersion: BackupManifest.currentFormatVersion,
        schemaVersion: DatabaseSchemaV3.version,
        appVersion: appVersion,
        createdAt: now,
        database: dbDigest,
        documents: documentDigests,
      );
      final manifestBytes = Uint8List.fromList(
        utf8.encode(jsonEncode(manifest.toJson())),
      );
      archive.addFile(
        ArchiveFile(
          BackupManifest.manifestFileName,
          manifestBytes.length,
          manifestBytes,
        ),
      );

      final encoded = ZipEncoder().encode(archive);
      final archiveBytes = Uint8List.fromList(encoded);
      final fileName = _formatBackupFileName(now);

      return BuiltBackupArchive(
        fileName: fileName,
        bytes: archiveBytes,
        createdAt: now,
        documentCount: documentDigests.length,
      );
    } finally {
      if (stagingDir.existsSync()) {
        await stagingDir.delete(recursive: true);
      }
    }
  }

  /// Updates `last_backup_at` in `app_settings` after a confirmed export.
  Future<void> recordLastBackupTimestamp(DateTime timestamp) async {
    final db = await _appDatabase.database;
    await db.rawInsert(
      '''
      INSERT OR REPLACE INTO ${DbTables.appSettings} (key, value)
      VALUES (?, ?)
      ''',
      <Object?>[_lastBackupAtKey, timestamp.toIso8601String()],
    );
  }

  /// Extracts and verifies [archiveBytes] in an isolated staging directory
  /// without touching the active database or `documents/` folder.
  Future<BackupPreviewSummary> inspectBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) async {
    final stagingDir = await Directory.systemTemp.createTemp(
      'ssms_backup_inspect_',
    );
    try {
      final verified = await _extractAndVerifyInStaging(
        archiveBytes: archiveBytes,
        stagingDir: stagingDir,
        fileName: fileName,
      );
      return verified.summary;
    } finally {
      if (stagingDir.existsSync()) {
        await stagingDir.delete(recursive: true);
      }
    }
  }

  /// Verifies [archiveBytes] in staging and performs a rollback-safe swap
  /// into active storage.
  Future<BackupPreviewSummary> restoreBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) async {
    final stagingDir = await Directory.systemTemp.createTemp(
      'ssms_backup_restore_',
    );
    final rollbackDir = await Directory.systemTemp.createTemp(
      'ssms_backup_rollback_',
    );

    try {
      final verified = await _extractAndVerifyInStaging(
        archiveBytes: archiveBytes,
        stagingDir: stagingDir,
        fileName: fileName,
      );

      await _snapshotActiveToRollback(rollbackDir);
      await _appDatabase.close();

      try {
        await _swapStagedIntoActive(stagingDir);
        await _appDatabase.open();
      } catch (error) {
        await _safeCloseDatabase();
        await _restoreFromRollback(rollbackDir);
        await _appDatabase.open();
        if (error is AppFailure) rethrow;
        throw CorruptedBackupFailure(cause: error);
      }

      return verified.summary;
    } finally {
      if (stagingDir.existsSync()) {
        await stagingDir.delete(recursive: true);
      }
      if (rollbackDir.existsSync()) {
        await rollbackDir.delete(recursive: true);
      }
    }
  }

  Future<({BackupManifest manifest, BackupPreviewSummary summary})>
  _extractAndVerifyInStaging({
    required Uint8List archiveBytes,
    required Directory stagingDir,
    String? fileName,
  }) async {
    if (archiveBytes.isEmpty) {
      throw const CorruptedBackupFailure();
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(archiveBytes, verify: true);
    } catch (error) {
      throw CorruptedBackupFailure(cause: error);
    }

    final stagingCanonical = p.canonicalize(stagingDir.path);
    for (final entry in archive.files) {
      final sanitizedSegments = _validateArchiveEntryPath(entry.name);
      final targetPath = p.joinAll(<String>[
        stagingCanonical,
        ...sanitizedSegments,
      ]);
      if (!p.isWithin(stagingCanonical, targetPath)) {
        throw const CorruptedBackupFailure();
      }

      if (entry.isFile) {
        final outFile = File(targetPath);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(entry.content as List<int>, flush: true);
      } else {
        await Directory(targetPath).create(recursive: true);
      }
    }

    final manifestFile = File(
      p.join(stagingCanonical, BackupManifest.manifestFileName),
    );
    if (!manifestFile.existsSync()) {
      throw const CorruptedBackupFailure();
    }

    final BackupManifest manifest;
    try {
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! Map) {
        throw const CorruptedBackupFailure();
      }
      manifest = BackupManifest.fromJson(Map<String, Object?>.from(decoded));
    } on AppFailure {
      rethrow;
    } catch (error) {
      throw CorruptedBackupFailure(cause: error);
    }

    if (manifest.backupFormatVersion != BackupManifest.currentFormatVersion ||
        manifest.schemaVersion < DatabaseSchemaV1.version ||
        manifest.schemaVersion > DatabaseSchemaV3.version) {
      throw const IncompatibleBackupVersionFailure();
    }

    if (manifest.database.path != BackupManifest.databaseEntryPath) {
      throw const CorruptedBackupFailure();
    }

    final stagedDbPath = p.join(
      stagingCanonical,
      BackupManifest.databaseEntryPath,
    );
    await _verifyFileDigest(
      filePath: stagedDbPath,
      expectedDigest: manifest.database,
    );

    final verifiedDocumentPaths = <String>{};
    for (final docDigest in manifest.documents) {
      final segments = _validateArchiveEntryPath(docDigest.path);
      if (segments.length < 2 ||
          segments.first != AppPaths.documentsFolderName) {
        throw const CorruptedBackupFailure();
      }
      final docFilePath = p.joinAll(<String>[stagingCanonical, ...segments]);
      if (!p.isWithin(stagingCanonical, docFilePath)) {
        throw const CorruptedBackupFailure();
      }
      await _verifyFileDigest(filePath: docFilePath, expectedDigest: docDigest);
      verifiedDocumentPaths.add(docDigest.path);
    }

    final summary = await _verifyStagedDatabase(
      stagedDbPath: stagedDbPath,
      stagingCanonical: stagingCanonical,
      manifest: manifest,
      verifiedDocumentPaths: verifiedDocumentPaths,
      fileName: fileName,
    );

    return (manifest: manifest, summary: summary);
  }

  Future<BackupPreviewSummary> _verifyStagedDatabase({
    required String stagedDbPath,
    required String stagingCanonical,
    required BackupManifest manifest,
    required Set<String> verifiedDocumentPaths,
    String? fileName,
  }) async {
    Database? stagedDb;
    try {
      stagedDb = await _appDatabase.databaseFactory.openDatabase(
        stagedDbPath,
        options: OpenDatabaseOptions(singleInstance: false),
      );

      final integrityRows = await stagedDb.rawQuery('PRAGMA integrity_check;');
      final integrityResult = integrityRows.isNotEmpty
          ? integrityRows.first.values.first?.toString().toLowerCase()
          : null;
      if (integrityResult != 'ok') {
        throw const CorruptedBackupFailure();
      }

      final fkRows = await stagedDb.rawQuery('PRAGMA foreign_key_check;');
      if (fkRows.isNotEmpty) {
        throw const CorruptedBackupFailure();
      }

      final docRows = await stagedDb.rawQuery(
        'SELECT file_path FROM ${DbTables.documents}',
      );
      for (final row in docRows) {
        final rawPath = row['file_path'];
        if (rawPath is! String || rawPath.trim().isEmpty) {
          throw const CorruptedBackupFailure();
        }
        final segments = _validateArchiveEntryPath(rawPath);
        if (segments.length < 2 ||
            segments.first != AppPaths.documentsFolderName) {
          throw const CorruptedBackupFailure();
        }
        if (!verifiedDocumentPaths.contains(rawPath)) {
          throw const CorruptedBackupFailure();
        }
        final diskFile = File(
          p.joinAll(<String>[stagingCanonical, ...segments]),
        );
        if (!diskFile.existsSync()) {
          throw const CorruptedBackupFailure();
        }
      }

      final expectedTables = manifest.schemaVersion == DatabaseSchemaV1.version
          ? DbTables.v1Tables
          : DbTables.all;
      final tableRowCounts = <String, int>{};
      for (final table in expectedTables) {
        final countRows = await stagedDb.rawQuery(
          'SELECT COUNT(*) AS cnt FROM $table',
        );
        tableRowCounts[table] = (countRows.first['cnt'] as int?) ?? 0;
      }

      return BackupPreviewSummary(
        fileName: fileName,
        createdAt: manifest.createdAt,
        schemaVersion: manifest.schemaVersion,
        appVersion: manifest.appVersion,
        tableRowCounts: tableRowCounts,
        documentCount: manifest.documents.length,
      );
    } on AppFailure {
      rethrow;
    } catch (error) {
      throw CorruptedBackupFailure(cause: error);
    } finally {
      if (stagedDb != null && stagedDb.isOpen) {
        await stagedDb.close();
      }
    }
  }

  Future<void> _verifyFileDigest({
    required String filePath,
    required BackupFileDigest expectedDigest,
  }) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw const CorruptedBackupFailure();
    }
    final bytes = await file.readAsBytes();
    if (bytes.length != expectedDigest.sizeBytes) {
      throw const CorruptedBackupFailure();
    }
    final actualSha = _sha256Hex(bytes);
    if (actualSha != expectedDigest.sha256) {
      throw const CorruptedBackupFailure();
    }
  }

  List<String> _validateArchiveEntryPath(String rawPath) {
    if (rawPath.isEmpty ||
        rawPath.contains('\\') ||
        rawPath.contains(':') ||
        rawPath.startsWith('/')) {
      throw const CorruptedBackupFailure();
    }
    final segments = rawPath.split('/');
    if (segments.isEmpty ||
        segments.any((s) => s.isEmpty || s == '.' || s == '..')) {
      throw const CorruptedBackupFailure();
    }
    return segments;
  }

  Future<void> _snapshotActiveToRollback(Directory rollbackDir) async {
    for (final suffix in const <String>['', '-wal', '-shm']) {
      final src = File('${_appPaths.databaseFilePath}$suffix');
      if (src.existsSync()) {
        await src.copy(
          p.join(rollbackDir.path, '${_appPaths.databaseFileName}$suffix'),
        );
      }
    }
    final activeDocs = Directory(_appPaths.documentsDirectoryPath);
    if (activeDocs.existsSync()) {
      await _copyDirectoryContents(
        source: activeDocs,
        destination: Directory(
          p.join(rollbackDir.path, AppPaths.documentsFolderName),
        ),
      );
    }
  }

  Future<void> _swapStagedIntoActive(Directory stagingDir) async {
    for (final suffix in const <String>['', '-wal', '-shm']) {
      final file = File('${_appPaths.databaseFilePath}$suffix');
      if (file.existsSync()) {
        await file.delete();
      }
    }

    final stagedDb = File(
      p.join(stagingDir.path, BackupManifest.databaseEntryPath),
    );
    await File(_appPaths.databaseFilePath).parent.create(recursive: true);
    await stagedDb.copy(_appPaths.databaseFilePath);

    final activeDocs = Directory(_appPaths.documentsDirectoryPath);
    if (activeDocs.existsSync()) {
      await activeDocs.delete(recursive: true);
    }
    final stagedDocs = Directory(
      p.join(stagingDir.path, AppPaths.documentsFolderName),
    );
    if (stagedDocs.existsSync()) {
      await _copyDirectoryContents(source: stagedDocs, destination: activeDocs);
    }
  }

  Future<void> _restoreFromRollback(Directory rollbackDir) async {
    for (final suffix in const <String>['', '-wal', '-shm']) {
      final active = File('${_appPaths.databaseFilePath}$suffix');
      if (active.existsSync()) {
        await active.delete();
      }
      final backup = File(
        p.join(rollbackDir.path, '${_appPaths.databaseFileName}$suffix'),
      );
      if (backup.existsSync()) {
        await backup.copy(active.path);
      }
    }

    final activeDocs = Directory(_appPaths.documentsDirectoryPath);
    if (activeDocs.existsSync()) {
      await activeDocs.delete(recursive: true);
    }
    final rollbackDocs = Directory(
      p.join(rollbackDir.path, AppPaths.documentsFolderName),
    );
    if (rollbackDocs.existsSync()) {
      await _copyDirectoryContents(
        source: rollbackDocs,
        destination: activeDocs,
      );
    }
  }

  Future<void> _safeCloseDatabase() async {
    try {
      await _appDatabase.close();
    } catch (_) {
      // Best-effort close before rollback.
    }
  }

  Future<void> _copyDirectoryContents({
    required Directory source,
    required Directory destination,
  }) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(
      recursive: true,
      followLinks: false,
    )) {
      final relPath = p.relative(entity.path, from: source.path);
      final targetPath = p.join(destination.path, relPath);
      if (entity is Directory) {
        await Directory(targetPath).create(recursive: true);
      } else if (entity is File) {
        await File(targetPath).parent.create(recursive: true);
        await entity.copy(targetPath);
      }
    }
  }

  static String _sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  static String _formatBackupFileName(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return 'stock_backup_$y$m${d}_$h$min$s.ssmsbackup';
  }
}
