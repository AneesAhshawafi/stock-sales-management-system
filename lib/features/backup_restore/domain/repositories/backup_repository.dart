import 'dart:typed_data';

import '../entities/backup_preview_summary.dart';
import '../entities/backup_result.dart';

/// Contract for creating, verifying, and restoring `.ssmsbackup` archives.
abstract interface class BackupRepository {
  /// Creates a consistent SQLite + `documents/` backup archive and exports it
  /// via SAF. Returns `null` if the user cancels the save dialog.
  Future<BackupResult?> createBackup();

  /// Prompts the user to pick a `.ssmsbackup` file via SAF and runs full
  /// staged verification before returning a preview summary. Returns `null` if
  /// the user cancels picking.
  Future<StagedBackupInspection?> pickAndInspectBackup();

  /// Validates [archiveBytes] in an isolated staging directory without
  /// modifying active data.
  Future<BackupPreviewSummary> inspectBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  });

  /// Verifies [archiveBytes] in staging and performs a rollback-safe swap into
  /// active storage.
  Future<BackupPreviewSummary> restoreBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  });
}
