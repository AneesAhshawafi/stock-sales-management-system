import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite data-access object for `units`.
class UnitsDao {
  const UnitsDao(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<List<Map<String, Object?>>> getAllRows({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.query(
      DbTables.units,
      where: isActive == null ? null : 'is_active = ?',
      whereArgs: isActive == null ? null : <Object?>[isActive ? 1 : 0],
      orderBy: 'is_active DESC, name COLLATE NOCASE ASC, id ASC',
    );
  }

  Future<Map<String, Object?>?> getRowById(
    int id, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.units,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  Future<int> insertRow({
    required String name,
    required bool isActive,
    required String createdAtIso,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.units, <String, Object?>{
      'name': name,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAtIso,
    });
  }

  Future<int> updateActive({
    required int id,
    required bool isActive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.units,
      <String, Object?>{'is_active': isActive ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// Checks whether the unit is referenced in `products`, `stock_movement_lines`,
  /// or `sale_lines`.
  Future<bool> isUnitReferenced(int id, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT 1 AS is_ref
      WHERE EXISTS (
        SELECT 1 FROM ${DbTables.products} WHERE unit_id = ?
      ) OR EXISTS (
        SELECT 1
        FROM ${DbTables.stockMovementLines} sml
        INNER JOIN ${DbTables.products} p ON p.id = sml.product_id
        WHERE p.unit_id = ?
      ) OR EXISTS (
        SELECT 1
        FROM ${DbTables.saleLines} sl
        INNER JOIN ${DbTables.products} p ON p.id = sl.product_id
        WHERE p.unit_id = ?
      )
      LIMIT 1
      ''',
      <Object?>[id, id, id],
    );
    return rows.isNotEmpty;
  }

  Future<int> deleteRow(int id, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.delete(
      DbTables.units,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
