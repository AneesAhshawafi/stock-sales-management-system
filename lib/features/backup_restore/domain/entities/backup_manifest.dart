import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';

/// Integrity metadata for a single file inside a `.ssmsbackup` archive.
class BackupFileDigest {
  const BackupFileDigest({
    required this.path,
    required this.sha256,
    required this.sizeBytes,
  });

  final String path;
  final String sha256;
  final int sizeBytes;

  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'sha256': sha256,
    'size_bytes': sizeBytes,
  };

  factory BackupFileDigest.fromJson(Map<String, Object?> json) {
    final path = json['path'];
    final sha256 = json['sha256'];
    final sizeBytes = json['size_bytes'];
    if (path is! String ||
        path.trim().isEmpty ||
        sha256 is! String ||
        sha256.trim().isEmpty ||
        sizeBytes is! int ||
        sizeBytes < 0) {
      throw const CorruptedBackupFailure();
    }
    return BackupFileDigest(
      path: path,
      sha256: sha256.toLowerCase(),
      sizeBytes: sizeBytes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackupFileDigest &&
          other.path == path &&
          other.sha256 == sha256 &&
          other.sizeBytes == sizeBytes;

  @override
  int get hashCode => Object.hash(path, sha256, sizeBytes);
}

/// Manifest stored as `manifest.json` inside a `.ssmsbackup` archive.
class BackupManifest {
  const BackupManifest({
    required this.backupFormatVersion,
    required this.schemaVersion,
    required this.appVersion,
    required this.createdAt,
    required this.database,
    required this.documents,
  });

  static const String currentFormatVersion = '1.0';
  static const String manifestFileName = 'manifest.json';
  static const String databaseEntryPath = 'database.sqlite';

  final String backupFormatVersion;
  final int schemaVersion;
  final String appVersion;
  final DateTime createdAt;
  final BackupFileDigest database;
  final List<BackupFileDigest> documents;

  Map<String, Object?> toJson() => <String, Object?>{
    'backup_format_version': backupFormatVersion,
    'schema_version': schemaVersion,
    'app_version': appVersion,
    'created_at': IsoDate.formatTimestamp(createdAt),
    'database': database.toJson(),
    'documents': documents.map((d) => d.toJson()).toList(growable: false),
  };

  factory BackupManifest.fromJson(Map<String, Object?> json) {
    final formatVersion = json['backup_format_version'];
    final schemaVersion = json['schema_version'];
    final appVersion = json['app_version'];
    final createdAtRaw = json['created_at'];
    final databaseRaw = json['database'];
    final documentsRaw = json['documents'];

    if (formatVersion is! String ||
        formatVersion.trim().isEmpty ||
        schemaVersion is! int ||
        schemaVersion <= 0 ||
        appVersion is! String ||
        appVersion.trim().isEmpty ||
        createdAtRaw is! String ||
        databaseRaw is! Map ||
        documentsRaw is! List) {
      throw const CorruptedBackupFailure();
    }

    final DateTime createdAt;
    try {
      createdAt = IsoDate.parseTimestamp(createdAtRaw);
    } on FormatException catch (error) {
      throw CorruptedBackupFailure(cause: error);
    }

    final database = BackupFileDigest.fromJson(
      Map<String, Object?>.from(databaseRaw),
    );

    final documents = <BackupFileDigest>[];
    for (final item in documentsRaw) {
      if (item is! Map) {
        throw const CorruptedBackupFailure();
      }
      documents.add(BackupFileDigest.fromJson(Map<String, Object?>.from(item)));
    }

    return BackupManifest(
      backupFormatVersion: formatVersion,
      schemaVersion: schemaVersion,
      appVersion: appVersion,
      createdAt: createdAt,
      database: database,
      documents: documents,
    );
  }
}
