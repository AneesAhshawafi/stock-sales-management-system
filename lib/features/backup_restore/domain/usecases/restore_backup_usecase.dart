import 'dart:typed_data';

import '../entities/backup_preview_summary.dart';
import '../repositories/backup_repository.dart';

/// Executes staged verify-before-swap restore from a `.ssmsbackup` archive.
class RestoreBackupUseCase {
  const RestoreBackupUseCase(this._repository);

  final BackupRepository _repository;

  Future<BackupPreviewSummary> call(
    Uint8List archiveBytes, {
    String? fileName,
  }) => _repository.restoreBackupBytes(archiveBytes, fileName: fileName);
}
