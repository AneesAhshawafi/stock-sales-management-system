import 'dart:typed_data';

import '../../domain/entities/backup_preview_summary.dart';
import '../../domain/entities/backup_result.dart';
import '../../domain/repositories/backup_repository.dart';
import '../../domain/repositories/saf_backup_gateway.dart';
import '../services/backup_archive_service.dart';

/// [BackupRepository] coordinating [BackupArchiveService] and
/// [SafBackupGateway].
class BackupRepositoryImpl implements BackupRepository {
  const BackupRepositoryImpl({
    required this._archiveService,
    required this._safGateway,
  });

  final BackupArchiveService _archiveService;
  final SafBackupGateway _safGateway;

  @override
  Future<BackupResult?> createBackup() async {
    final built = await _archiveService.buildBackupArchive();
    final savedUri = await _safGateway.saveBackupBytes(
      fileName: built.fileName,
      bytes: built.bytes,
    );
    if (savedUri == null) {
      return null;
    }

    await _archiveService.recordLastBackupTimestamp(built.createdAt);
    return BackupResult(
      fileName: built.fileName,
      createdAt: built.createdAt,
      documentCount: built.documentCount,
      archiveSizeBytes: built.bytes.length,
      savedUri: savedUri,
    );
  }

  @override
  Future<StagedBackupInspection?> pickAndInspectBackup() async {
    final picked = await _safGateway.pickBackupFileBytes();
    if (picked == null) {
      return null;
    }
    final summary = await _archiveService.inspectBackupBytes(
      picked.bytes,
      fileName: picked.fileName,
    );
    return StagedBackupInspection(summary: summary, archiveBytes: picked.bytes);
  }

  @override
  Future<BackupPreviewSummary> inspectBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) {
    return _archiveService.inspectBackupBytes(archiveBytes, fileName: fileName);
  }

  @override
  Future<BackupPreviewSummary> restoreBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) {
    return _archiveService.restoreBackupBytes(archiveBytes, fileName: fileName);
  }
}
