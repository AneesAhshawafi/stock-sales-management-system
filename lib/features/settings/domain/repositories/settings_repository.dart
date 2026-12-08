import 'package:stock_sales_management_system/core/domain/local_user.dart';

import '../entities/app_settings_state.dart';

/// Contract for local operator management and `app_settings` persistence.
abstract interface class SettingsRepository {
  /// Returns all local users ordered with active users first, then by ID.
  Future<List<LocalUser>> getUsers();

  /// Returns a single user by [userId], or `null` if not found.
  Future<LocalUser?> getUserById(int userId);

  /// Creates a new active local user with [displayName].
  Future<LocalUser> createUser(String displayName);

  /// Updates [LocalUser.displayName] for [userId].
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  });

  /// Updates [LocalUser.isActive] for [userId].
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  });

  /// Returns `true` if [userId] is referenced by any ledger table
  /// (`sales`, `stock_movements`, or `cash_transactions`).
  Future<bool> hasLedgerReferences(int userId);

  /// Deletes [userId] when unreferenced and not active.
  Future<void> deleteUser(int userId);

  /// Reads the current [AppSettingsState] from `app_settings`.
  Future<AppSettingsState> getAppSettings();

  /// Sets `active_user_id` in `app_settings`.
  Future<void> setActiveUserId(int userId);

  /// Sets `require_receipt_document` in `app_settings`.
  Future<void> setRequireReceiptDocument(bool required);

  /// Sets `onboarding_completed` in `app_settings`.
  Future<void> setOnboardingCompleted(bool completed);

  /// Returns `true` when [warehouseId] references an existing active warehouse.
  Future<bool> isActiveWarehouseExists(int warehouseId);

  /// Sets `sales_warehouse_id` in `app_settings`.
  Future<void> setSalesWarehouseId(int warehouseId);

  /// Sets `enable_central_working_date` in `app_settings`.
  Future<void> setEnableCentralWorkingDate(bool enabled);

  /// Sets `enable_operation_date_reminder` in `app_settings`.
  Future<void> setEnableOperationDateReminder(bool enabled);

  /// Sets `enable_low_stock_alerts` in `app_settings`.
  Future<void> setEnableLowStockAlerts(bool enabled);
}
