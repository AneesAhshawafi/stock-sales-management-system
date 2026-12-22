import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite Data Access Object for financial and inventory reports across arbitrary
/// date ranges, warehouse filters, product filters, and ending stock balances.
class ReportsDao {
  const ReportsDao(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<String> getCurrency({TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.appSettings,
      columns: const <String>['value'],
      where: 'key = ?',
      whereArgs: const <Object?>[AppSettingKeys.currency],
      limit: 1,
    );
    if (rows.isEmpty) {
      return 'YER';
    }
    final raw = (rows.single['value'] as String?)?.trim();
    return (raw == null || raw.isEmpty) ? 'YER' : raw;
  }

  Future<String?> getWarehouseName(
    int? warehouseId, {
    TransactionContext? tx,
  }) async {
    if (warehouseId == null) return null;
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.warehouses,
      columns: const <String>['name'],
      where: 'id = ?',
      whereArgs: <Object?>[warehouseId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.single['name'] as String?;
  }

  /// Sums all posted/reversed cash transactions strictly before [startInclusive].
  Future<int> queryCashBalanceBefore(
    String startInclusive, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT COALESCE(
        SUM(
          CASE
            WHEN direction = 'in' THEN amount_minor
            ELSE -amount_minor
          END
        ),
        0
      ) AS balance_minor
      FROM ${DbTables.cashTransactions}
      WHERE status IN ('posted', 'reversed')
        AND occurred_at < ?
      ''',
      <Object?>[startInclusive],
    );
    if (rows.isEmpty) {
      return 0;
    }
    return (rows.single['balance_minor'] as int?) ?? 0;
  }

  /// Fetches all posted/reversed cash transactions within
  /// `[startInclusive, endInclusive]`, ordered deterministically by
  /// `(occurred_at ASC, id ASC)`. Optionally restricts sale rows to [warehouseId].
  Future<List<Map<String, Object?>>> queryFinancialEntriesForDay({
    required String startInclusive,
    required String endInclusive,
    int? warehouseId,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final args = <Object?>[startInclusive, endInclusive];
    final warehouseClause = warehouseId == null
        ? ''
        : ' AND s.warehouse_id = ?';
    if (warehouseId != null) {
      args.add(warehouseId);
    }

    return executor.rawQuery('''
      SELECT
        ct.id,
        ct.transaction_type,
        ct.direction,
        ct.occurred_at,
        ct.amount_minor,
        ct.description,
        ct.sale_id,
        ct.status,
        u.display_name AS operator_name,
        s.invoice_number AS invoice_number,
        s.warehouse_id AS sale_warehouse_id
      FROM ${DbTables.cashTransactions} ct
      INNER JOIN ${DbTables.users} u ON u.id = ct.created_by
      LEFT JOIN ${DbTables.sales} s ON s.id = ct.sale_id
      WHERE ct.status IN ('posted', 'reversed')
        AND ct.occurred_at >= ?
        AND ct.occurred_at <= ?$warehouseClause
      ORDER BY ct.occurred_at ASC, ct.id ASC
      ''', args);
  }

  /// Batch loads all document file paths for [cashTransactionIds] and [saleIds].
  Future<({Map<int, List<String>> byCashTxId, Map<int, List<String>> bySaleId})>
  queryDocumentsForFinancialEntries({
    required List<int> cashTransactionIds,
    required List<int> saleIds,
    TransactionContext? tx,
  }) async {
    final byCashTxId = <int, List<String>>{};
    final bySaleId = <int, List<String>>{};
    final executor = await _appDatabase.executorFor(tx);

    if (cashTransactionIds.isNotEmpty) {
      final uniqueIds = cashTransactionIds.toSet().toList(growable: false);
      final placeholders = List<String>.filled(
        uniqueIds.length,
        '?',
      ).join(', ');
      final rows = await executor.rawQuery('''
        SELECT cash_transaction_id, file_path
        FROM ${DbTables.documents}
        WHERE cash_transaction_id IN ($placeholders)
        ORDER BY id ASC
      ''', uniqueIds);
      for (final row in rows) {
        final txId = row['cash_transaction_id'] as int?;
        final path = row['file_path'] as String?;
        if (txId != null && path != null && path.trim().isNotEmpty) {
          byCashTxId.putIfAbsent(txId, () => <String>[]).add(path);
        }
      }
    }

    if (saleIds.isNotEmpty) {
      final uniqueIds = saleIds.toSet().toList(growable: false);
      final placeholders = List<String>.filled(
        uniqueIds.length,
        '?',
      ).join(', ');
      final rows = await executor.rawQuery('''
        SELECT sale_id, file_path
        FROM ${DbTables.documents}
        WHERE sale_id IN ($placeholders)
        ORDER BY id ASC
      ''', uniqueIds);
      for (final row in rows) {
        final sId = row['sale_id'] as int?;
        final path = row['file_path'] as String?;
        if (sId != null && path != null && path.trim().isNotEmpty) {
          bySaleId.putIfAbsent(sId, () => <String>[]).add(path);
        }
      }
    }

    return (byCashTxId: byCashTxId, bySaleId: bySaleId);
  }

  /// Batch loads all document file paths for [movementIds].
  Future<Map<int, List<String>>> queryDocumentsForMovements(
    List<int> movementIds, {
    TransactionContext? tx,
  }) async {
    if (movementIds.isEmpty) return const <int, List<String>>{};
    final executor = await _appDatabase.executorFor(tx);
    final uniqueIds = movementIds.toSet().toList(growable: false);
    final placeholders = List<String>.filled(uniqueIds.length, '?').join(', ');
    final rows = await executor.rawQuery('''
      SELECT stock_movement_id, file_path
      FROM ${DbTables.documents}
      WHERE stock_movement_id IN ($placeholders)
      ORDER BY id ASC
    ''', uniqueIds);

    final result = <int, List<String>>{};
    for (final row in rows) {
      final movementId = row['stock_movement_id'] as int?;
      final path = row['file_path'] as String?;
      if (movementId != null && path != null && path.trim().isNotEmpty) {
        result.putIfAbsent(movementId, () => <String>[]).add(path);
      }
    }
    return result;
  }

  /// Fetches line items for [saleIds] joined with product and unit names.
  Future<List<Map<String, Object?>>> querySaleLinesBySaleIds(
    List<int> saleIds, {
    TransactionContext? tx,
  }) async {
    if (saleIds.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final executor = await _appDatabase.executorFor(tx);
    final placeholders = List<String>.filled(saleIds.length, '?').join(', ');
    return executor.rawQuery('''
      SELECT
        sl.sale_id,
        sl.product_id,
        COALESCE(p.parent_product_id, p.id) AS stock_product_id,
        p.name AS product_name,
        u.name AS unit_name,
        sl.quantity,
        sl.unit_price_minor,
        sl.line_total_minor
      FROM ${DbTables.saleLines} sl
      INNER JOIN ${DbTables.products} p ON p.id = sl.product_id
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      WHERE sl.sale_id IN ($placeholders)
      ORDER BY sl.id ASC
      ''', saleIds);
  }

  /// Fetches individual non-sale stock movement lines (`opening`, `receipt`,
  /// `issue`, `transfer`, `correction`) for `[startInclusive, endInclusive]`,
  /// optionally scoped by [warehouseId], [productIds], and [productTypeDbValue].
  Future<List<Map<String, Object?>>> queryNonSaleStockMovementsForDay({
    required String startInclusive,
    required String endInclusive,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    String? productTypeDbValue,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final args = <Object?>[startInclusive, endInclusive];
    final extraClauses = StringBuffer();

    if (warehouseId != null) {
      extraClauses.write(
        ' AND (m.warehouse_id = ? OR m.target_warehouse_id = ?)',
      );
      args.addAll(<Object?>[warehouseId, warehouseId]);
    }
    if (productIds.isNotEmpty) {
      final list = productIds.toList(growable: false);
      final placeholders = List<String>.filled(list.length, '?').join(', ');
      extraClauses.write(
        ' AND COALESCE(p.parent_product_id, l.product_id) IN ($placeholders)',
      );
      args.addAll(list);
    } else if (productTypeDbValue != null) {
      extraClauses.write(' AND p.product_type = ?');
      args.add(productTypeDbValue);
    }

    return executor.rawQuery('''
      SELECT
        m.id AS movement_id,
        m.movement_type,
        m.direction,
        m.warehouse_id,
        m.target_warehouse_id,
        COALESCE(w_src.name, 'المخزن الرئيسي') AS warehouse_name,
        w_dst.name AS target_warehouse_name,
        m.occurred_at,
        m.description AS movement_description,
        m.document_number,
        l.product_id,
        l.quantity,
        l.line_description,
        p.name AS product_name,
        u.name AS unit_name,
        usr.display_name AS operator_name
      FROM ${DbTables.stockMovements} m
      INNER JOIN ${DbTables.stockMovementLines} l ON l.movement_id = m.id
      INNER JOIN ${DbTables.products} p ON p.id = l.product_id
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      INNER JOIN ${DbTables.users} usr ON usr.id = m.created_by
      LEFT JOIN ${DbTables.warehouses} w_src ON w_src.id = m.warehouse_id
      LEFT JOIN ${DbTables.warehouses} w_dst ON w_dst.id = m.target_warehouse_id
      WHERE m.status IN ('posted', 'reversed')
        AND m.movement_type != 'sale'
        AND m.occurred_at >= ?
        AND m.occurred_at <= ?$extraClauses
      ORDER BY m.occurred_at ASC, m.id ASC, l.id ASC
      ''', args);
  }

  /// Fetches `sale` stock movements aggregated per `(product_id, created_by)`
  /// for `[startInclusive, endInclusive]`, optionally scoped by [warehouseId],
  /// [productIds], and [productTypeDbValue].
  Future<List<Map<String, Object?>>> queryAggregatedSaleMovementsForDay({
    required String startInclusive,
    required String endInclusive,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    String? productTypeDbValue,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final args = <Object?>[startInclusive, endInclusive];
    final extraClauses = StringBuffer();

    if (warehouseId != null) {
      extraClauses.write(' AND m.warehouse_id = ?');
      args.add(warehouseId);
    }
    if (productIds.isNotEmpty) {
      final list = productIds.toList(growable: false);
      final placeholders = List<String>.filled(list.length, '?').join(', ');
      extraClauses.write(
        ' AND COALESCE(p.parent_product_id, l.product_id) IN ($placeholders)',
      );
      args.addAll(list);
    } else if (productTypeDbValue != null) {
      extraClauses.write(' AND p.product_type = ?');
      args.add(productTypeDbValue);
    }

    return executor.rawQuery('''
      SELECT
        l.product_id,
        p.name AS product_name,
        u.name AS unit_name,
        m.created_by,
        usr.display_name AS operator_name,
        SUM(l.quantity) AS total_quantity,
        MAX(m.occurred_at) AS latest_occurred_at
      FROM ${DbTables.stockMovements} m
      INNER JOIN ${DbTables.stockMovementLines} l ON l.movement_id = m.id
      INNER JOIN ${DbTables.products} p ON p.id = l.product_id
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      INNER JOIN ${DbTables.users} usr ON usr.id = m.created_by
      WHERE m.status IN ('posted', 'reversed')
        AND m.movement_type = 'sale'
        AND m.occurred_at >= ?
        AND m.occurred_at <= ?$extraClauses
      GROUP BY l.product_id, m.created_by
      ORDER BY p.name ASC, usr.display_name ASC
      ''', args);
  }

  /// Computes exact remaining stock balances up to and including [endInclusive]
  /// for [targetProductIds] (or active main products matching [productTypeDbValue]
  /// — all active main products when `null` — when [targetProductIds] is empty)
  /// in [warehouseId] (or across all warehouses when null).
  Future<List<Map<String, Object?>>> queryEndingStockBalancesAsOf({
    required String endInclusive,
    int? warehouseId,
    Set<int> targetProductIds = const <int>{},
    String? productTypeDbValue,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final args = <Object?>[];

    final String sumExpr;
    if (warehouseId != null) {
      sumExpr = '''
        COALESCE(
          SUM(
            CASE
              WHEN m.id IS NULL THEN 0
              WHEN m.warehouse_id = ? AND m.direction = 'in' THEN l.quantity
              WHEN m.warehouse_id = ? AND m.direction = 'out' THEN -l.quantity
              WHEN m.target_warehouse_id = ? AND m.direction = 'out' THEN l.quantity
              WHEN m.target_warehouse_id = ? AND m.direction = 'in' THEN -l.quantity
              ELSE 0
            END
          ),
          0
        )
      ''';
      args.addAll(<Object?>[
        warehouseId,
        warehouseId,
        warehouseId,
        warehouseId,
      ]);
    } else {
      sumExpr = '''
        COALESCE(
          SUM(
            CASE
              WHEN m.id IS NULL THEN 0
              WHEN m.target_warehouse_id IS NOT NULL THEN 0
              WHEN m.direction = 'in' THEN l.quantity
              ELSE -l.quantity
            END
          ),
          0
        )
      ''';
    }

    args.add(endInclusive);

    final String whereSql;
    if (targetProductIds.isNotEmpty) {
      final list = targetProductIds.toList(growable: false);
      final placeholders = List<String>.filled(list.length, '?').join(', ');
      // Resolve any variant IDs to their parent product so ending stock stats
      // always reflect the real stock balance instead of showing 0 for variants.
      whereSql =
          'WHERE p.id IN (SELECT COALESCE(parent_product_id, id) '
          'FROM ${DbTables.products} WHERE id IN ($placeholders))';
      args.addAll(list);
    } else if (productTypeDbValue != null) {
      whereSql =
          'WHERE p.is_active = 1 AND p.product_type = ? '
          'AND p.parent_product_id IS NULL';
      args.add(productTypeDbValue);
    } else {
      whereSql = 'WHERE p.is_active = 1 AND p.parent_product_id IS NULL';
    }

    return executor.rawQuery('''
      SELECT
        p.id AS product_id,
        p.name AS product_name,
        u.name AS unit_name,
        $sumExpr AS balance_scaled
      FROM ${DbTables.products} p
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      LEFT JOIN ${DbTables.stockMovementLines} l ON l.product_id = p.id
      LEFT JOIN ${DbTables.stockMovements} m ON m.id = l.movement_id
        AND m.status IN ('posted', 'reversed')
        AND m.occurred_at <= ?
      $whereSql
      GROUP BY p.id, p.name, u.name
      ORDER BY p.name ASC
      ''', args);
  }
}
