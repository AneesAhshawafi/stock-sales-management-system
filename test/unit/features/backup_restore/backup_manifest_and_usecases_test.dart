import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_manifest.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_preview_summary.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_result.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/repositories/backup_repository.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/usecases/create_backup_usecase.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/usecases/inspect_backup_usecase.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/usecases/restore_backup_usecase.dart';

class _StubBackupRepository implements BackupRepository {
  BackupResult? nextCreateResult;
  StagedBackupInspection? nextPickResult;
  BackupPreviewSummary? lastSummary;

  @override
  Future<BackupResult?> createBackup() async => nextCreateResult;

  @override
  Future<BackupPreviewSummary> inspectBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) async {
    return lastSummary!;
  }

  @override
  Future<StagedBackupInspection?> pickAndInspectBackup() async =>
      nextPickResult;

  @override
  Future<BackupPreviewSummary> restoreBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) async {
    return lastSummary!;
  }
}

void main() {
  test('BackupManifest serializes and validates required fields', () {
    final manifest = BackupManifest(
      backupFormatVersion: '1.0',
      schemaVersion: 1,
      appVersion: '0.1.0+1',
      createdAt: DateTime(2026, 12, 4, 15, 30),
      database: const BackupFileDigest(
        path: 'database.sqlite',
        sha256: 'abc123',
        sizeBytes: 1024,
      ),
      documents: const <BackupFileDigest>[
        BackupFileDigest(
          path: 'documents/2026/12/doc.jpg',
          sha256: 'def456',
          sizeBytes: 512,
        ),
      ],
    );

    final decoded = BackupManifest.fromJson(manifest.toJson());
    expect(decoded.backupFormatVersion, '1.0');
    expect(decoded.schemaVersion, 1);
    expect(decoded.database, manifest.database);
    expect(decoded.documents, manifest.documents);

    expect(
      () => BackupManifest.fromJson(<String, Object?>{'schema_version': 'bad'}),
      throwsA(isA<CorruptedBackupFailure>()),
    );
  });

  test('Backup use cases delegate cleanly and handle cancellation', () async {
    final repo = _StubBackupRepository();
    final create = CreateBackupUseCase(repo);
    final inspect = InspectBackupUseCase(repo);
    final restore = RestoreBackupUseCase(repo);

    expect(await create(), isNull);
    expect(await inspect.pickAndInspect(), isNull);

    final summary = BackupPreviewSummary(
      fileName: 'backup.ssmsbackup',
      createdAt: DateTime(2026, 12, 4, 12, 0),
      schemaVersion: 1,
      appVersion: '0.1.0+1',
      tableRowCounts: const <String, int>{'products': 3},
      documentCount: 1,
    );
    repo.lastSummary = summary;
    final bytes = Uint8List.fromList(<int>[1, 2, 3]);
    expect((await inspect(bytes)).documentCount, 1);
    expect((await restore(bytes)).tableRowCounts['products'], 3);
  });
}
