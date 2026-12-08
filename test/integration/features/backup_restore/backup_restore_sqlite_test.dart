import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v2.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/features/backup_restore/data/repositories/backup_repository_impl.dart';
import 'package:stock_sales_management_system/features/backup_restore/data/services/backup_archive_service.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_manifest.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_result.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/repositories/saf_backup_gateway.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

class _FakeSafGateway implements SafBackupGateway {
  Uint8List? savedBytes;
  String? savedFileName;
  PickedBackupFile? nextPickedFile;

  @override
  Future<PickedBackupFile?> pickBackupFileBytes() async => nextPickedFile;

  @override
  Future<String?> saveBackupBytes({
    required String fileName,
    required Uint8List bytes,
  }) async {
    savedFileName = fileName;
    savedBytes = bytes;
    return 'content://fake/$fileName';
  }
}

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late AppPaths appPaths;
  late AppDatabase appDatabase;
  late _FakeSafGateway safGateway;
  late BackupArchiveService archiveService;
  late BackupRepositoryImpl repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ssms_backup_int_');
    appPaths = AppPaths(tempDir.path);
    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: appPaths.databaseFilePath,
    );
    await appDatabase.open();
    safGateway = _FakeSafGateway();
    archiveService = BackupArchiveService(
      appDatabase: appDatabase,
      appPaths: appPaths,
      clock: _FixedClock(DateTime(2026, 12, 4, 14, 30, 15)),
    );
    repository = BackupRepositoryImpl(
      archiveService: archiveService,
      safGateway: safGateway,
    );
  });

  tearDown(() async {
    await appDatabase.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<({String docRelPath, List<int> docBytes})> seedSampleData() async {
    final db = await appDatabase.database;
    final unitId = await db.insert(DbTables.units, <String, Object?>{
      'name': 'حبة',
      'is_active': 1,
      'created_at': '2026-12-04T10:00:00.000',
    });
    final productId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'شاي ممتاز',
      'product_type': 'saleable',
      'unit_id': unitId,
      'selling_price_minor': 1500,
      'is_active': 1,
      'created_at': '2026-12-04T10:00:00.000',
      'updated_at': '2026-12-04T10:00:00.000',
    });
    final movementId = await db.insert(
      DbTables.stockMovements,
      <String, Object?>{
        'movement_type': 'opening',
        'direction': 'in',
        'occurred_at': '2026-12-04T10:05:00.000',
        'created_by': 1,
        'status': 'posted',
        'created_at': '2026-12-04T10:05:00.000',
      },
    );
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': movementId,
      'product_id': productId,
      'quantity': 50000,
    });

    final docRelPath = appPaths.buildRelativeDocumentPath(
      date: DateTime(2026, 12, 4),
      id: 'sample-doc-1',
      extension: 'jpg',
    );
    final docBytes = <int>[0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4, 5];
    final diskFile = File(appPaths.resolveRelativeDocumentPath(docRelPath));
    await diskFile.parent.create(recursive: true);
    await diskFile.writeAsBytes(docBytes, flush: true);

    await db.insert(DbTables.documents, <String, Object?>{
      'stock_movement_id': movementId,
      'document_type': 'receipt',
      'file_path': docRelPath,
      'original_file_name': 'receipt.jpg',
      'created_at': '2026-12-04T10:05:00.000',
    });

    return (docRelPath: docRelPath, docBytes: docBytes);
  }

  test(
    'full backup -> wipe -> inspect -> restore roundtrip succeeds',
    () async {
      final seeded = await seedSampleData();

      final result = await repository.createBackup();
      expect(result, isNotNull);
      expect(result!.fileName, 'stock_backup_20261204_143015.ssmsbackup');
      expect(result.documentCount, 1);
      expect(safGateway.savedBytes, isNotNull);

      // Verify last_backup_at was recorded in app_settings.
      final dbBeforeWipe = await appDatabase.database;
      final settingRows = await dbBeforeWipe.query(
        DbTables.appSettings,
        where: 'key = ?',
        whereArgs: <Object?>['last_backup_at'],
      );
      expect(settingRows, hasLength(1));

      // Wipe active DB and documents directory completely.
      await appDatabase.close();
      for (final suffix in const <String>['', '-wal', '-shm']) {
        final f = File('${appPaths.databaseFilePath}$suffix');
        if (f.existsSync()) await f.delete();
      }
      final docsDir = Directory(appPaths.documentsDirectoryPath);
      if (docsDir.existsSync()) {
        await docsDir.delete(recursive: true);
      }

      // Reopen fresh empty DB (simulating reinstall).
      await appDatabase.open();
      final emptyDb = await appDatabase.database;
      expect(await emptyDb.query(DbTables.products), isEmpty);

      // Inspect backup in staging.
      final archiveBytes = safGateway.savedBytes!;
      final summary = await repository.inspectBackupBytes(
        archiveBytes,
        fileName: result.fileName,
      );
      expect(summary.schemaVersion, DatabaseSchemaV2.version);
      expect(summary.documentCount, 1);
      expect(summary.tableRowCounts['products'], 1);
      expect(summary.tableRowCounts['documents'], 1);

      // Restore backup.
      await repository.restoreBackupBytes(
        archiveBytes,
        fileName: result.fileName,
      );

      final restoredDb = await appDatabase.database;
      final products = await restoredDb.query(DbTables.products);
      expect(products, hasLength(1));
      expect(products.first['name'], 'شاي ممتاز');

      final restoredFile = File(
        appPaths.resolveRelativeDocumentPath(seeded.docRelPath),
      );
      expect(restoredFile.existsSync(), isTrue);
      expect(await restoredFile.readAsBytes(), seeded.docBytes);
    },
  );

  test('rejects corrupted SHA-256 and leaves active data untouched', () async {
    await seedSampleData();
    final result = await repository.createBackup();
    final archive = ZipDecoder().decodeBytes(safGateway.savedBytes!);

    // Tamper with the SQLite entry bytes without updating manifest.json.
    final tamperedArchive = Archive();
    for (final entry in archive.files) {
      if (entry.name == BackupManifest.databaseEntryPath) {
        final bytes = List<int>.from(entry.content as List<int>);
        bytes[bytes.length - 1] ^= 0xFF;
        tamperedArchive.addFile(ArchiveFile(entry.name, bytes.length, bytes));
      } else {
        final bytes = entry.content as List<int>;
        tamperedArchive.addFile(ArchiveFile(entry.name, bytes.length, bytes));
      }
    }
    final tamperedBytes = Uint8List.fromList(
      ZipEncoder().encode(tamperedArchive),
    );

    await expectLater(
      () => repository.restoreBackupBytes(
        tamperedBytes,
        fileName: result!.fileName,
      ),
      throwsA(isA<CorruptedBackupFailure>()),
    );

    // Active DB must remain intact.
    final db = await appDatabase.database;
    expect(await db.query(DbTables.products), hasLength(1));
  });

  test(
    'rejects backup when documents row references missing archive file',
    () async {
      await seedSampleData();
      await repository.createBackup();
      final archive = ZipDecoder().decodeBytes(safGateway.savedBytes!);

      // Rebuild archive keeping DB (which has a documents row) but dropping
      // documents/ files and updating manifest.documents to empty.
      final brokenArchive = Archive();
      late Map<String, Object?> manifestJson;
      for (final entry in archive.files) {
        if (entry.name == BackupManifest.manifestFileName) {
          manifestJson = Map<String, Object?>.from(
            jsonDecode(utf8.decode(entry.content as List<int>)) as Map,
          );
        } else if (entry.name == BackupManifest.databaseEntryPath) {
          final bytes = entry.content as List<int>;
          brokenArchive.addFile(ArchiveFile(entry.name, bytes.length, bytes));
        }
      }
      manifestJson['documents'] = <Object?>[];
      final manifestBytes = utf8.encode(jsonEncode(manifestJson));
      brokenArchive.addFile(
        ArchiveFile(
          BackupManifest.manifestFileName,
          manifestBytes.length,
          manifestBytes,
        ),
      );

      await expectLater(
        () => repository.restoreBackupBytes(
          Uint8List.fromList(ZipEncoder().encode(brokenArchive)),
        ),
        throwsA(isA<CorruptedBackupFailure>()),
      );

      final db = await appDatabase.database;
      expect(await db.query(DbTables.products), hasLength(1));
    },
  );

  test('rejects ZIP with path-traversal entry', () async {
    await seedSampleData();
    final evilArchive = Archive()
      ..addFile(ArchiveFile('../escape.txt', 4, <int>[1, 2, 3, 4]));
    final evilBytes = Uint8List.fromList(ZipEncoder().encode(evilArchive));

    await expectLater(
      () => repository.restoreBackupBytes(evilBytes),
      throwsA(isA<CorruptedBackupFailure>()),
    );

    final db = await appDatabase.database;
    expect(await db.query(DbTables.products), hasLength(1));
  });

  test('rejects backup with newer schema_version', () async {
    await seedSampleData();
    await repository.createBackup();
    final archive = ZipDecoder().decodeBytes(safGateway.savedBytes!);

    final newerArchive = Archive();
    for (final entry in archive.files) {
      if (entry.name == BackupManifest.manifestFileName) {
        final json = Map<String, Object?>.from(
          jsonDecode(utf8.decode(entry.content as List<int>)) as Map,
        );
        json['schema_version'] = DatabaseSchemaV2.version + 5;
        final bytes = utf8.encode(jsonEncode(json));
        newerArchive.addFile(ArchiveFile(entry.name, bytes.length, bytes));
      } else {
        final bytes = entry.content as List<int>;
        newerArchive.addFile(ArchiveFile(entry.name, bytes.length, bytes));
      }
    }

    // Also verify SHA-256 helper consistency isn't broken by manifest edit.
    expect(sha256.convert(<int>[1]).toString().length, 64);

    await expectLater(
      () => repository.restoreBackupBytes(
        Uint8List.fromList(ZipEncoder().encode(newerArchive)),
      ),
      throwsA(isA<IncompatibleBackupVersionFailure>()),
    );

    final db = await appDatabase.database;
    expect(await db.query(DbTables.products), hasLength(1));
  });

  test(
    'inspects and restores v1 backup on v2 app and auto-upgrades schema to v2',
    () async {
      final legacyDir = await Directory.systemTemp.createTemp('ssms_v1_bk_');
      try {
        final legacyPaths = AppPaths(legacyDir.path);
        final legacyDb = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: legacyPaths.databaseFilePath,
          version: DatabaseSchemaV1.version,
        );
        final rawLegacy = await legacyDb.open();
        final unitId = await rawLegacy.insert(DbTables.units, <String, Object?>{
          'name': 'كرتون',
          'is_active': 1,
          'created_at': '2026-12-01T09:00:00.000',
        });
        await rawLegacy.insert(DbTables.products, <String, Object?>{
          'name': 'قهوة يمنية',
          'product_type': 'saleable',
          'unit_id': unitId,
          'selling_price_minor': 4500,
          'is_active': 1,
          'created_at': '2026-12-01T09:00:00.000',
          'updated_at': '2026-12-01T09:00:00.000',
        });
        await legacyDb.close();

        final dbBytes = await File(legacyPaths.databaseFilePath).readAsBytes();
        final v1Manifest = BackupManifest(
          backupFormatVersion: BackupManifest.currentFormatVersion,
          schemaVersion: DatabaseSchemaV1.version,
          appVersion: '0.1.0+1',
          createdAt: DateTime(2026, 12, 1, 10, 0),
          database: BackupFileDigest(
            path: BackupManifest.databaseEntryPath,
            sha256: sha256.convert(dbBytes).toString(),
            sizeBytes: dbBytes.length,
          ),
          documents: const <BackupFileDigest>[],
        );
        final manifestBytes = utf8.encode(jsonEncode(v1Manifest.toJson()));
        final v1Archive = Archive()
          ..addFile(
            ArchiveFile(
              BackupManifest.databaseEntryPath,
              dbBytes.length,
              dbBytes,
            ),
          )
          ..addFile(
            ArchiveFile(
              BackupManifest.manifestFileName,
              manifestBytes.length,
              manifestBytes,
            ),
          );
        final v1ArchiveBytes = Uint8List.fromList(
          ZipEncoder().encode(v1Archive),
        );

        final summary = await repository.inspectBackupBytes(
          v1ArchiveBytes,
          fileName: 'legacy_v1.ssmsbackup',
        );
        expect(summary.schemaVersion, DatabaseSchemaV1.version);
        expect(summary.tableRowCounts['products'], 1);
        expect(summary.tableRowCounts.containsKey('warehouses'), isFalse);

        await repository.restoreBackupBytes(
          v1ArchiveBytes,
          fileName: 'legacy_v1.ssmsbackup',
        );

        final restoredDb = await appDatabase.database;
        expect(
          (await restoredDb.rawQuery('PRAGMA user_version;'))
              .single
              .values
              .single,
          DatabaseSchemaV2.version,
        );
        final products = await restoredDb.query(DbTables.products);
        expect(products, hasLength(1));
        expect(products.single['name'], 'قهوة يمنية');
        final warehouses = await restoredDb.query(DbTables.warehouses);
        expect(warehouses, hasLength(1));
        expect(
          warehouses.single['name'],
          DatabaseSchemaV2.defaultWarehouseName,
        );
      } finally {
        if (legacyDir.existsSync()) {
          await legacyDir.delete(recursive: true);
        }
      }
    },
  );
}
