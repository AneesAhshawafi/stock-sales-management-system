import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite data-access object for `stock_movements` and `stock_movement_lines`.
class InventoryDao {
  const InventoryDao(this._appDatabase);

  final AppDatabase _appDatabase;

  /// Queries derived product stock balances (`SUM(in) - SUM(out)` over
  /// `'posted'` and `'reversed'` movements) for `saleable` and `consumable`
  /// products.
  Future<List<Map<String, Object?>>> queryStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (activeOnly) {
      whereClauses.add('p.is_active = 1');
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
      SELECT
        p.id AS product_id,
        p.name AS product_name,
        p.product_type,
        p.unit_id,
        u.name AS unit_name,
        p.low_stock_threshold,
        p.is_active,
        COALESCE(
          SUM(
            CASE
              WHEN m.status IN ('posted', 'reversed') AND m.direction = 'in' THEN l.quantity
              WHEN m.status IN ('posted', 'reversed') AND m.direction = 'out' THEN -l.quantity
              ELSE 0
            END
          ),
          0
        ) AS current_balance,
        MAX(
          CASE
            WHEN m.movement_type = 'opening' AND m.status IN ('posted', 'reversed') THEN 1
            ELSE 0
          END
        ) AS has_opening_balance
      FROM ${DbTables.products} p
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      LEFT JOIN ${DbTables.stockMovementLines} l ON l.product_id = p.id
      LEFT JOIN ${DbTables.stockMovements} m ON m.id = l.movement_id
      $whereSql
      GROUP BY
        p.id,
        p.name,
        p.product_type,
        p.unit_id,
        u.name,
        p.low_stock_threshold,
        p.is_active
      ORDER BY p.is_active DESC, p.name COLLATE NOCASE ASC, p.id ASC
      ''', args);
  }

  /// Queries a single product row with its unit name for validation & display.
  Future<Map<String, Object?>?> queryProductInfo(
    int productId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT
        p.id,
        p.name,
        p.product_type,
        p.unit_id,
        u.name AS unit_name,
        p.low_stock_threshold,
        p.is_active
      FROM ${DbTables.products} p
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      WHERE p.id = ?
      LIMIT 1
      ''',
      <Object?>[productId],
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  /// Computes the derived stock balance (`SUM(in) - SUM(out)` scaled x1000)
  /// for [productId] over `'posted'` and `'reversed'` movements.
  Future<int> queryProductBalance(
    int productId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT
        COALESCE(
          SUM(
            CASE
              WHEN m.direction = 'in' THEN l.quantity
              WHEN m.direction = 'out' THEN -l.quantity
              ELSE 0
            END
          ),
          0
        ) AS balance
      FROM ${DbTables.stockMovementLines} l
      INNER JOIN ${DbTables.stockMovements} m ON m.id = l.movement_id
      WHERE l.product_id = ?
        AND m.status IN ('posted', 'reversed')
      ''',
      <Object?>[productId],
    );
    return (rows.single['balance']! as num).toInt();
  }

  /// Returns `true` when [productId] already has a posted or reversed
  /// `'opening'` stock movement line.
  Future<bool> hasOpeningMovement(
    int productId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT 1 AS has_opening
      FROM ${DbTables.stockMovementLines} l
      INNER JOIN ${DbTables.stockMovements} m ON m.id = l.movement_id
      WHERE l.product_id = ?
        AND m.movement_type = 'opening'
        AND m.status IN ('posted', 'reversed')
      LIMIT 1
      ''',
      <Object?>[productId],
    );
    return rows.isNotEmpty;
  }

  Future<int> insertMovement({
    required String movementTypeDbValue,
    required String directionDbValue,
    required String occurredAtIso,
    required int createdByUserId,
    required String statusDbValue,
    required String createdAtIso,
    required TransactionContext tx,
    String? description,
    String? documentNumber,
    int? saleId,
    int? reversedId,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': movementTypeDbValue,
      'direction': directionDbValue,
      'occurred_at': occurredAtIso,
      'description': description,
      'document_number': documentNumber,
      'sale_id': saleId,
      'reversed_id': reversedId,
      'created_by': createdByUserId,
      'status': statusDbValue,
      'created_at': createdAtIso,
    });
  }

  Future<int> insertMovementLine({
    required int movementId,
    required int productId,
    required int quantityScaled,
    required TransactionContext tx,
    String? lineDescription,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': movementId,
      'product_id': productId,
      'quantity': quantityScaled,
      'line_description': lineDescription,
    });
  }

  Future<Map<String, Object?>?> getMovementHeaderById(
    int movementId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.stockMovements,
      where: 'id = ?',
      whereArgs: <Object?>[movementId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  Future<Map<String, Object?>?> getMovementHeaderBySaleId(
    int saleId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.stockMovements,
      where: 'sale_id = ?',
      whereArgs: <Object?>[saleId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  Future<List<Map<String, Object?>>> getMovementLinesByMovementIds(
    List<int> movementIds, {
    TransactionContext? tx,
  }) async {
    if (movementIds.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final executor = await _appDatabase.executorFor(tx);
    final placeholders = List<String>.filled(
      movementIds.length,
      '?',
    ).join(', ');
    return executor.rawQuery('''
      SELECT
        l.id,
        l.movement_id,
        l.product_id,
        l.quantity,
        l.line_description,
        p.name AS product_name,
        u.name AS unit_name
      FROM ${DbTables.stockMovementLines} l
      INNER JOIN ${DbTables.products} p ON p.id = l.product_id
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      WHERE l.movement_id IN ($placeholders)
      ORDER BY l.id ASC
      ''', movementIds);
  }

  Future<int> markMovementReversed(
    int movementId, {
    required TransactionContext tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.stockMovements,
      <String, Object?>{'status': 'reversed'},
      where: "id = ? AND status = 'posted'",
      whereArgs: <Object?>[movementId],
    );
  }

  Future<List<Map<String, Object?>>> queryStockLedgerHeaders({
    int? productId,
    String? movementTypeDbValue,
    String? startOccurredAtIso,
    String? endOccurredAtIso,
    required int limit,
    required int offset,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final whereClauses = <String>["m.status IN ('posted', 'reversed')"];
    final args = <Object?>[];

    if (productId != null) {
      whereClauses.add('''
        EXISTS (
          SELECT 1
          FROM ${DbTables.stockMovementLines} fl
          WHERE fl.movement_id = m.id AND fl.product_id = ?
        )
      ''');
      args.add(productId);
    }

    if (movementTypeDbValue != null) {
      whereClauses.add('m.movement_type = ?');
      args.add(movementTypeDbValue);
    }

    if (startOccurredAtIso != null && endOccurredAtIso != null) {
      whereClauses.add('m.occurred_at >= ? AND m.occurred_at <= ?');
      args.add(startOccurredAtIso);
      args.add(endOccurredAtIso);
    }

    args.add(limit);
    args.add(offset);

    return executor.rawQuery('''
      SELECT
        m.id,
        m.movement_type,
        m.direction,
        m.occurred_at,
        m.description,
        m.document_number,
        m.sale_id,
        m.reversed_id,
        m.created_by,
        m.status,
        m.created_at,
        u.display_name AS created_by_display_name,
        rev.id AS reversed_by_movement_id
      FROM ${DbTables.stockMovements} m
      INNER JOIN ${DbTables.users} u ON u.id = m.created_by
      LEFT JOIN ${DbTables.stockMovements} rev ON rev.reversed_id = m.id
      WHERE ${whereClauses.join(' AND ')}
      ORDER BY m.occurred_at DESC, m.id DESC
      LIMIT ? OFFSET ?
      ''', args);
  }

  Future<String?> readAppSetting(String key, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.appSettings,
      columns: const <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single['value'] as String?;
  }

  Future<Map<String, Object?>?> getUserById(
    int userId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.users,
      columns: const <String>['id', 'display_name', 'is_active'],
      where: 'id = ?',
      whereArgs: <Object?>[userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  static String _escapeLike(String input) {
    return input
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }
}
