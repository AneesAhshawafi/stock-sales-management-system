/// Snapshot of application-level settings stored in `app_settings`.
class AppSettingsState {
  const AppSettingsState({
    required this.activeUserId,
    required this.requireReceiptDocument,
    required this.currency,
    required this.schemaVersion,
    this.onboardingCompleted = false,
    this.lastBackupAt,
    this.salesWarehouseId = 1,
    this.enableCentralWorkingDate = true,
    this.enableOperationDateReminder = true,
    this.enableLowStockAlerts = true,
  });

  final int activeUserId;
  final bool requireReceiptDocument;
  final String currency;
  final int schemaVersion;
  final bool onboardingCompleted;
  final DateTime? lastBackupAt;
  final int salesWarehouseId;
  final bool enableCentralWorkingDate;
  final bool enableOperationDateReminder;
  final bool enableLowStockAlerts;

  AppSettingsState copyWith({
    int? activeUserId,
    bool? requireReceiptDocument,
    String? currency,
    int? schemaVersion,
    bool? onboardingCompleted,
    DateTime? lastBackupAt,
    bool clearLastBackupAt = false,
    int? salesWarehouseId,
    bool? enableCentralWorkingDate,
    bool? enableOperationDateReminder,
    bool? enableLowStockAlerts,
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
      salesWarehouseId: salesWarehouseId ?? this.salesWarehouseId,
      enableCentralWorkingDate:
          enableCentralWorkingDate ?? this.enableCentralWorkingDate,
      enableOperationDateReminder:
          enableOperationDateReminder ?? this.enableOperationDateReminder,
      enableLowStockAlerts: enableLowStockAlerts ?? this.enableLowStockAlerts,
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
          other.lastBackupAt == lastBackupAt &&
          other.salesWarehouseId == salesWarehouseId &&
          other.enableCentralWorkingDate == enableCentralWorkingDate &&
          other.enableOperationDateReminder == enableOperationDateReminder &&
          other.enableLowStockAlerts == enableLowStockAlerts;

  @override
  int get hashCode => Object.hash(
    activeUserId,
    requireReceiptDocument,
    currency,
    schemaVersion,
    onboardingCompleted,
    lastBackupAt,
    salesWarehouseId,
    enableCentralWorkingDate,
    enableOperationDateReminder,
    enableLowStockAlerts,
  );
}
