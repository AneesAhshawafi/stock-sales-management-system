/// Snapshot of application-level settings stored in `app_settings`.
class AppSettingsState {
  const AppSettingsState({
    required this.activeUserId,
    required this.requireReceiptDocument,
    required this.currency,
    required this.schemaVersion,
    this.onboardingCompleted = false,
    this.lastBackupAt,
  });

  final int activeUserId;
  final bool requireReceiptDocument;
  final String currency;
  final int schemaVersion;
  final bool onboardingCompleted;
  final DateTime? lastBackupAt;

  AppSettingsState copyWith({
    int? activeUserId,
    bool? requireReceiptDocument,
    String? currency,
    int? schemaVersion,
    bool? onboardingCompleted,
    DateTime? lastBackupAt,
    bool clearLastBackupAt = false,
  }) {
    return AppSettingsState(
      activeUserId: activeUserId ?? this.activeUserId,
      requireReceiptDocument:
          requireReceiptDocument ?? this.requireReceiptDocument,
      currency: currency ?? this.currency,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      lastBackupAt: clearLastBackupAt
          ? null
          : (lastBackupAt ?? this.lastBackupAt),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettingsState &&
          other.activeUserId == activeUserId &&
          other.requireReceiptDocument == requireReceiptDocument &&
          other.currency == currency &&
          other.schemaVersion == schemaVersion &&
          other.onboardingCompleted == onboardingCompleted &&
          other.lastBackupAt == lastBackupAt;

  @override
  int get hashCode => Object.hash(
    activeUserId,
    requireReceiptDocument,
    currency,
    schemaVersion,
    onboardingCompleted,
    lastBackupAt,
  );
}
