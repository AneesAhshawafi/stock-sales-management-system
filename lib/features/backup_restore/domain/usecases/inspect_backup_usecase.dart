import 'dart:typed_data';

import '../entities/backup_preview_summary.dart';
import '../entities/backup_result.dart';
import '../repositories/backup_repository.dart';

/// Picks and/or inspects a `.ssmsbackup` archive in an isolated staging area.
class InspectBackupUseCase {
  const InspectBackupUseCase(this._repository);

  final BackupRepository _repository;

  Future<StagedBackupInspection?> pickAndInspect() =>
      _repository.pickAndInspectBackup();

  Future<BackupPreviewSummary> call(
    Uint8List archiveBytes, {
    String? fileName,
  }) => _repository.inspectBackupBytes(archiveBytes, fileName: fileName);
}
