/// Verified summary shown to the user before confirming a restore.
class BackupPreviewSummary {
  const BackupPreviewSummary({
    required this.createdAt,
    required this.schemaVersion,
    required this.appVersion,
    required this.tableRowCounts,
    required this.documentCount,
    this.fileName,
  });

  final String? fileName;
  final DateTime createdAt;
  final int schemaVersion;
  final String appVersion;
  final Map<String, int> tableRowCounts;
  final int documentCount;
}
