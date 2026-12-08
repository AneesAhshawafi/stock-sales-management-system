import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite Data Access Object for daily financial and inventory reports.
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
  /// `(occurred_at ASC, id ASC)`.
  Future<List<Map<String, Object?>>> queryFinancialEntriesForDay({
    required String startInclusive,
    required String endInclusive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.rawQuery(
      '''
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
        COALESCE(d_ct.file_path, d_sale.file_path) AS attachment_relative_path
      FROM ${DbTables.cashTransactions} ct
      INNER JOIN ${DbTables.users} u ON u.id = ct.created_by
      LEFT JOIN ${DbTables.sales} s ON s.id = ct.sale_id
      LEFT JOIN ${DbTables.documents} d_ct ON d_ct.id = (
        SELECT d2.id
        FROM ${DbTables.documents} d2
        WHERE d2.cash_transaction_id = ct.id
        ORDER BY d2.id ASC
        LIMIT 1
      )
      LEFT JOIN ${DbTables.documents} d_sale ON d_sale.id = (
        SELECT d3.id
        FROM ${DbTables.documents} d3
        WHERE d3.sale_id = ct.sale_id
        ORDER BY d3.id ASC
        LIMIT 1
      )
      WHERE ct.status IN ('posted', 'reversed')
        AND ct.occurred_at >= ?
        AND ct.occurred_at <= ?
      ORDER BY ct.occurred_at ASC, ct.id ASC
      ''',
      <Object?>[startInclusive, endInclusive],
    );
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
  /// `issue`, `correction`) for `[startInclusive, endInclusive]`.
  Future<List<Map<String, Object?>>> queryNonSaleStockMovementsForDay({
    required String startInclusive,
    required String endInclusive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.rawQuery(
      '''
      SELECT
        m.id AS movement_id,
        m.movement_type,
        m.direction,
        m.occurred_at,
        m.description AS movement_description,
        m.document_number,
        l.product_id,
        l.quantity,
        l.line_description,
        p.name AS product_name,
        u.name AS unit_name,
        usr.display_name AS operator_name,
        d.file_path AS attachment_relative_path
      FROM ${DbTables.stockMovements} m
      INNER JOIN ${DbTables.stockMovementLines} l ON l.movement_id = m.id
      INNER JOIN ${DbTables.products} p ON p.id = l.product_id
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      INNER JOIN ${DbTables.users} usr ON usr.id = m.created_by
      LEFT JOIN ${DbTables.documents} d ON d.id = (
        SELECT d4.id
        FROM ${DbTables.documents} d4
        WHERE d4.stock_movement_id = m.id
        ORDER BY d4.id ASC
        LIMIT 1
      )
      WHERE m.status IN ('posted', 'reversed')
        AND m.movement_type != 'sale'
        AND m.occurred_at >= ?
        AND m.occurred_at <= ?
      ORDER BY m.occurred_at ASC, m.id ASC, l.id ASC
      ''',
      <Object?>[startInclusive, endInclusive],
    );
  }

  /// Fetches daily `sale` stock movements aggregated per `(product_id, created_by)`.
  Future<List<Map<String, Object?>>> queryAggregatedSaleMovementsForDay({
    required String startInclusive,
    required String endInclusive,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.rawQuery(
      '''
      SELECT
        l.product_id,
        p.name AS product_name,
        u.name AS unit_name,
        m.created_by,
        usr.display_name AS operator_name,
        SUM(l.quantity) AS total_quantity,
        MIN(m.occurred_at) AS first_occurred_at
      FROM ${DbTables.stockMovements} m
      INNER JOIN ${DbTables.stockMovementLines} l ON l.movement_id = m.id
      INNER JOIN ${DbTables.products} p ON p.id = l.product_id
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      INNER JOIN ${DbTables.users} usr ON usr.id = m.created_by
      WHERE m.status IN ('posted', 'reversed')
        AND m.movement_type = 'sale'
        AND m.occurred_at >= ?
        AND m.occurred_at <= ?
      GROUP BY l.product_id, m.created_by
      ORDER BY p.name ASC, usr.display_name ASC
      ''',
      <Object?>[startInclusive, endInclusive],
    );
  }
}
