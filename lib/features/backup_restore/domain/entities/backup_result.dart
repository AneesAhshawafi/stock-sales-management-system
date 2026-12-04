import 'dart:typed_data';

import 'backup_preview_summary.dart';

/// Metadata returned after a `.ssmsbackup` archive is exported via SAF.
class BackupResult {
  const BackupResult({
    required this.fileName,
    required this.createdAt,
    required this.documentCount,
    required this.archiveSizeBytes,
    required this.savedUri,
  });

  final String fileName;
  final DateTime createdAt;
  final int documentCount;
  final int archiveSizeBytes;
  final String savedUri;
}

/// Raw backup archive selected by the user via SAF.
class PickedBackupFile {
  const PickedBackupFile({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

/// Verified backup preview paired with the raw archive bytes for confirmed
/// restore execution.
class StagedBackupInspection {
  const StagedBackupInspection({
    required this.summary,
    required this.archiveBytes,
  });

  final BackupPreviewSummary summary;
  final Uint8List archiveBytes;
}
