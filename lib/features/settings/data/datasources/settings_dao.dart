import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite data-access object for `users` and `app_settings`.
class SettingsDao {
  const SettingsDao(this._appDatabase);

  static const String lastBackupAtKey = 'last_backup_at';

  final AppDatabase _appDatabase;

  Future<List<Map<String, Object?>>> queryUsers({
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.rawQuery('''
      SELECT id, display_name, is_active
      FROM ${DbTables.users}
      ORDER BY is_active DESC, id ASC
    ''');
  }

  Future<Map<String, Object?>?> queryUserById(
    int userId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT id, display_name, is_active
      FROM ${DbTables.users}
      WHERE id = ?
      LIMIT 1
      ''',
      <Object?>[userId],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> insertUser(String displayName, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.users, <String, Object?>{
      'display_name': displayName,
      'is_active': 1,
    });
  }

  Future<int> updateUserActive({
    required int userId,
    required bool isActive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.users,
      <String, Object?>{'is_active': isActive ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<int> updateUserDisplayName({
    required int userId,
    required String displayName,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.users,
      <String, Object?>{'display_name': displayName},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<bool> hasLedgerReferences(int userId, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT CASE
        WHEN EXISTS (SELECT 1 FROM ${DbTables.sales} WHERE created_by = ?) THEN 1
        WHEN EXISTS (SELECT 1 FROM ${DbTables.stockMovements} WHERE created_by = ?) THEN 1
        WHEN EXISTS (SELECT 1 FROM ${DbTables.cashTransactions} WHERE created_by = ?) THEN 1
        ELSE 0
      END AS has_refs
      ''',
      <Object?>[userId, userId, userId],
    );
    if (rows.isEmpty) return false;
    return (rows.first['has_refs'] as int? ?? 0) == 1;
  }

  Future<int> deleteUser(int userId, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.delete(
      DbTables.users,
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<Map<String, String>> queryAllSettings({TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      'SELECT key, value FROM ${DbTables.appSettings}',
    );
    final map = <String, String>{};
    for (final row in rows) {
      final key = row['key'] as String?;
      final value = row['value'] as String?;
      if (key != null && value != null) {
        map[key] = value;
      }
    }
    return map;
  }

  Future<void> upsertSetting({
    required String key,
    required String value,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    await executor.rawInsert(
      '''
      INSERT OR REPLACE INTO ${DbTables.appSettings} (key, value)
      VALUES (?, ?)
      ''',
      <Object?>[key, value],
    );
  }

  Future<bool> isActiveWarehouseExists(
    int warehouseId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT 1 AS exists_flag
      FROM ${DbTables.warehouses}
      WHERE id = ? AND is_active = 1
      LIMIT 1
      ''',
      <Object?>[warehouseId],
    );
    return rows.isNotEmpty;
  }
}
