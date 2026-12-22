import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v2.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v3.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';

import '../../domain/entities/app_settings_state.dart';
import '../../domain/repositories/settings_repository.dart';
import '../datasources/settings_dao.dart';

/// SQLite-backed implementation of [SettingsRepository].
class SettingsRepositoryImpl implements SettingsRepository {
  const SettingsRepositoryImpl({required this._dao});

  final SettingsDao _dao;

  @override
  Future<List<LocalUser>> getUsers() async {
    final rows = await _dao.queryUsers();
    return rows.map(_mapUser).toList(growable: false);
  }

  @override
  Future<LocalUser?> getUserById(int userId) async {
    final row = await _dao.queryUserById(userId);
    return row == null ? null : _mapUser(row);
  }

  @override
  Future<LocalUser> createUser(String displayName) async {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'أدخل اسم المستخدم.');
    }
    final id = await _dao.insertUser(trimmed);
    final created = await _dao.queryUserById(id);
    if (created == null) {
      throw const UnexpectedFailure();
    }
    return _mapUser(created);
  }

  @override
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  }) async {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'أدخل اسم المستخدم.');
    }
    final updated = await _dao.updateUserDisplayName(
      userId: userId,
      displayName: trimmed,
    );
    if (updated == 0) {
      throw const NotFoundFailure();
    }
    final row = await _dao.queryUserById(userId);
    if (row == null) {
      throw const NotFoundFailure();
    }
    return _mapUser(row);
  }

  @override
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  }) async {
    final updated = await _dao.updateUserActive(
      userId: userId,
      isActive: isActive,
    );
    if (updated == 0) {
      throw const NotFoundFailure();
    }
    final row = await _dao.queryUserById(userId);
    if (row == null) {
      throw const NotFoundFailure();
    }
    return _mapUser(row);
  }

  @override
  Future<bool> hasLedgerReferences(int userId) {
    return _dao.hasLedgerReferences(userId);
  }

  @override
  Future<void> deleteUser(int userId) async {
    try {
      final deleted = await _dao.deleteUser(userId);
      if (deleted == 0) {
        throw const NotFoundFailure();
      }
    } on DatabaseException catch (error) {
      if (error.isForeignKeyConstraintError()) {
        throw CannotDeleteReferencedRecordFailure(cause: error);
      }
      rethrow;
    }
  }

  @override
  Future<AppSettingsState> getAppSettings() async {
    final map = await _dao.queryAllSettings();
    final activeUserId =
        int.tryParse(map[AppSettingKeys.activeUserId] ?? '') ??
        LocalUser.defaultPrimaryUserId;
    final requireReceiptDocument =
        (map[AppSettingKeys.requireReceiptDocument] ?? 'false').toLowerCase() ==
        'true';
    final onboardingCompleted =
        (map[AppSettingKeys.onboardingCompleted] ?? 'false').toLowerCase() ==
        'true';
    final currency = map[AppSettingKeys.currency] ?? 'YER';
    final schemaVersion =
        int.tryParse(map[AppSettingKeys.schemaVersion] ?? '') ??
        DatabaseSchemaV3.version;
    final parsedSalesWarehouseId = int.tryParse(
      map[AppSettingKeys.salesWarehouseId] ?? '',
    );
    final salesWarehouseId =
        (parsedSalesWarehouseId != null && parsedSalesWarehouseId > 0)
        ? parsedSalesWarehouseId
        : DatabaseSchemaV2.defaultWarehouseId;
    final enableCentralWorkingDate =
        (map[AppSettingKeys.enableCentralWorkingDate] ?? 'true')
            .toLowerCase() ==
        'true';
    final enableOperationDateReminder =
        (map[AppSettingKeys.enableOperationDateReminder] ?? 'true')
            .toLowerCase() ==
        'true';
    final enableLowStockAlerts =
        (map[AppSettingKeys.enableLowStockAlerts] ?? 'true').toLowerCase() ==
        'true';

    DateTime? lastBackupAt;
    final rawBackupAt = map[SettingsDao.lastBackupAtKey];
    if (rawBackupAt != null && rawBackupAt.trim().isNotEmpty) {
      try {
        lastBackupAt = IsoDate.parseTimestamp(rawBackupAt);
      } on FormatException {
        lastBackupAt = null;
      }
    }

    return AppSettingsState(
      activeUserId: activeUserId,
      requireReceiptDocument: requireReceiptDocument,
      currency: currency,
      schemaVersion: schemaVersion,
      onboardingCompleted: onboardingCompleted,
      lastBackupAt: lastBackupAt,
      salesWarehouseId: salesWarehouseId,
      enableCentralWorkingDate: enableCentralWorkingDate,
      enableOperationDateReminder: enableOperationDateReminder,
      enableLowStockAlerts: enableLowStockAlerts,
    );
  }

  @override
  Future<void> setActiveUserId(int userId) {
    return _dao.upsertSetting(
      key: AppSettingKeys.activeUserId,
      value: userId.toString(),
    );
  }

  @override
  Future<void> setRequireReceiptDocument(bool required) {
    return _dao.upsertSetting(
      key: AppSettingKeys.requireReceiptDocument,
      value: required ? 'true' : 'false',
    );
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) {
    return _dao.upsertSetting(
      key: AppSettingKeys.onboardingCompleted,
      value: completed ? 'true' : 'false',
    );
  }

  @override
  Future<bool> isActiveWarehouseExists(int warehouseId) {
    return _dao.isActiveWarehouseExists(warehouseId);
  }

  @override
  Future<void> setSalesWarehouseId(int warehouseId) {
    return _dao.upsertSetting(
      key: AppSettingKeys.salesWarehouseId,
      value: warehouseId.toString(),
    );
  }

  @override
  Future<void> setEnableCentralWorkingDate(bool enabled) {
    return _dao.upsertSetting(
      key: AppSettingKeys.enableCentralWorkingDate,
      value: enabled ? 'true' : 'false',
    );
  }

  @override
  Future<void> setEnableOperationDateReminder(bool enabled) {
    return _dao.upsertSetting(
      key: AppSettingKeys.enableOperationDateReminder,
      value: enabled ? 'true' : 'false',
    );
  }

  @override
  Future<void> setEnableLowStockAlerts(bool enabled) {
    return _dao.upsertSetting(
      key: AppSettingKeys.enableLowStockAlerts,
      value: enabled ? 'true' : 'false',
    );
  }

  static LocalUser _mapUser(Map<String, Object?> row) {
    return LocalUser(
      id: row['id'] as int,
      displayName: row['display_name'] as String,
      isActive: (row['is_active'] as int? ?? 1) == 1,
    );
  }
}

extension on DatabaseException {
  bool isForeignKeyConstraintError() {
    final msg = toString().toLowerCase();
    return msg.contains('foreign key constraint');
  }
}
