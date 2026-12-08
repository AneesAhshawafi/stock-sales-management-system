import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite data-access object for the `warehouses` table.
class WarehousesDao {
  const WarehousesDao(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<List<Map<String, Object?>>> queryAll({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final where = isActive == null ? null : 'is_active = ?';
    final whereArgs = isActive == null ? null : <Object?>[isActive ? 1 : 0];
    return executor.query(
      DbTables.warehouses,
      where: where,
      whereArgs: whereArgs,
      orderBy: 'is_default DESC, id ASC',
    );
  }

  Future<Map<String, Object?>?> queryById(
    int id, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.warehouses,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single;
  }

  Future<int> insert({
    required String name,
    required bool isDefault,
    required bool isActive,
    required String createdAtIso,
    required String updatedAtIso,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.warehouses, <String, Object?>{
      'name': name,
      'is_default': isDefault ? 1 : 0,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAtIso,
      'updated_at': updatedAtIso,
    });
  }

  Future<int> updateName({
    required int id,
    required String name,
    required String updatedAtIso,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.warehouses,
      <String, Object?>{'name': name, 'updated_at': updatedAtIso},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
