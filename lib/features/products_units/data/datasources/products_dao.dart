import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite data-access object for `products`.
class ProductsDao {
  const ProductsDao(this._appDatabase);

  final AppDatabase _appDatabase;

  static const String _selectWithUnit =
      '''
    SELECT
      p.id,
      p.name,
      p.product_type,
      p.unit_id,
      u.name AS unit_name,
      p.selling_price_minor,
      p.low_stock_threshold,
      p.is_active,
      p.created_at,
      p.updated_at,
      p.parent_product_id,
      parent.name AS parent_product_name
    FROM ${DbTables.products} p
    INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
    LEFT JOIN ${DbTables.products} parent ON parent.id = p.parent_product_id
  ''';

  Future<List<Map<String, Object?>>> queryProducts({
    String? searchQuery,
    String? productTypeDbValue,
    bool? isActive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (isActive != null) {
      whereClauses.add('p.is_active = ?');
      args.add(isActive ? 1 : 0);
    }

    if (productTypeDbValue != null) {
      whereClauses.add('p.product_type = ?');
      args.add(productTypeDbValue);
    }

    final trimmedQuery = searchQuery?.trim() ?? '';
    if (trimmedQuery.isNotEmpty) {
      whereClauses.add("p.name LIKE ? ESCAPE '\\'");
      args.add('%${_escapeLike(trimmedQuery)}%');
    }

    final whereSql = whereClauses.isEmpty
        ? ''
        : 'WHERE ${whereClauses.join(' AND ')}';

    return executor.rawQuery('''
      $_selectWithUnit
      $whereSql
      ORDER BY p.is_active DESC, p.name COLLATE NOCASE ASC, p.id ASC
      ''', args);
  }

  Future<Map<String, Object?>?> getRowById(
    int id, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      $_selectWithUnit
      WHERE p.id = ?
      LIMIT 1
      ''',
      <Object?>[id],
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  Future<int> insertRow({
    required String name,
    required String productTypeDbValue,
    required int unitId,
    required int? sellingPriceMinor,
    required int? lowStockThresholdScaled,
    required bool isActive,
    required String createdAtIso,
    required String updatedAtIso,
    int? parentProductId,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.products, <String, Object?>{
      'name': name,
      'product_type': productTypeDbValue,
      'unit_id': unitId,
      'selling_price_minor': sellingPriceMinor,
      'low_stock_threshold': lowStockThresholdScaled,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAtIso,
      'updated_at': updatedAtIso,
      'parent_product_id': parentProductId,
    });
  }

  Future<int> updateRow({
    required int id,
    required String name,
    required String productTypeDbValue,
    required int unitId,
    required int? sellingPriceMinor,
    required int? lowStockThresholdScaled,
    required bool isActive,
    required String updatedAtIso,
    int? parentProductId,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.products,
      <String, Object?>{
        'name': name,
        'product_type': productTypeDbValue,
        'unit_id': unitId,
        'selling_price_minor': sellingPriceMinor,
        'low_stock_threshold': lowStockThresholdScaled,
        'is_active': isActive ? 1 : 0,
        'updated_at': updatedAtIso,
        'parent_product_id': parentProductId,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<int> updateActive({
    required int id,
    required bool isActive,
    required String updatedAtIso,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.products,
      <String, Object?>{
        'is_active': isActive ? 1 : 0,
        'updated_at': updatedAtIso,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<bool> isProductReferenced(int id, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT 1 AS is_ref
      WHERE EXISTS (
        SELECT 1 FROM ${DbTables.stockMovementLines} WHERE product_id = ?
      ) OR EXISTS (
        SELECT 1 FROM ${DbTables.saleLines} WHERE product_id = ?
      )
      LIMIT 1
      ''',
      <Object?>[id, id],
    );
    return rows.isNotEmpty;
  }

  Future<bool> hasVariants(int id, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      'SELECT 1 AS has_variants FROM ${DbTables.products} '
      'WHERE parent_product_id = ? LIMIT 1',
      <Object?>[id],
    );
    return rows.isNotEmpty;
  }

  Future<bool> hasSaleLines(int id, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT 1 AS has_sales
      FROM ${DbTables.saleLines}
      WHERE product_id = ?
      LIMIT 1
      ''',
      <Object?>[id],
    );
    return rows.isNotEmpty;
  }

  Future<int> deleteRow(int id, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.delete(
      DbTables.products,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  static String _escapeLike(String input) {
    return input
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }
}
