import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite Data Access Object for `sales`, `sale_lines`, and joined metadata.
class SalesDao {
  const SalesDao(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<int> getActiveUserId({TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.appSettings,
      columns: const <String>['value'],
      where: 'key = ?',
      whereArgs: const <Object?>[AppSettingKeys.activeUserId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return LocalUser.defaultPrimaryUserId;
    }
    final rawValue = rows.single['value'] as String?;
    final parsed = int.tryParse((rawValue ?? '').trim());
    if (parsed == null || parsed <= 0) {
      return LocalUser.defaultPrimaryUserId;
    }
    return parsed;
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

  Future<Map<int, Map<String, Object?>>> getProductsByIds(
    List<int> productIds, {
    TransactionContext? tx,
  }) async {
    if (productIds.isEmpty) {
      return const <int, Map<String, Object?>>{};
    }
    final uniqueIds = productIds.toSet().toList(growable: false);
    final placeholders = List<String>.filled(uniqueIds.length, '?').join(',');
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery('''
      SELECT
        p.id,
        p.name,
        p.product_type,
        p.is_active,
        p.unit_id,
        u.name AS unit_name
      FROM ${DbTables.products} p
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      WHERE p.id IN ($placeholders)
      ''', uniqueIds);

    final result = <int, Map<String, Object?>>{};
    for (final row in rows) {
      result[row['id'] as int] = row;
    }
    return result;
  }

  /// Allocates the next daily sequential `INV-YYYYMMDD-0001` number inside
  /// [tx], expanding naturally past 4 digits when > 9999 invoices occur.
  Future<String> allocateNextInvoiceNumber({
    required String compactDate,
    required TransactionContext tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final prefix = 'INV-$compactDate-';
    final rows = await executor.query(
      DbTables.sales,
      columns: const <String>['invoice_number'],
      where: 'invoice_number LIKE ?',
      whereArgs: <Object?>['$prefix%'],
    );

    var maxSeq = 0;
    for (final row in rows) {
      final invoiceNumber = row['invoice_number'] as String?;
      if (invoiceNumber == null || !invoiceNumber.startsWith(prefix)) {
        continue;
      }
      final suffix = invoiceNumber.substring(prefix.length);
      final parsed = int.tryParse(suffix);
      if (parsed != null && parsed > maxSeq) {
        maxSeq = parsed;
      }
    }

    final nextSeq = maxSeq + 1;
    final paddedSeq = nextSeq.toString().padLeft(4, '0');
    return '$prefix$paddedSeq';
  }

  Future<int> insertSale({
    required String invoiceNumber,
    required String occurredAtIso,
    required int createdByUserId,
    required String statusDbValue,
    required int totalMinor,
    required String createdAtIso,
    required TransactionContext tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.sales, <String, Object?>{
      'invoice_number': invoiceNumber,
      'occurred_at': occurredAtIso,
      'created_by': createdByUserId,
      'status': statusDbValue,
      'total_minor': totalMinor,
      'created_at': createdAtIso,
    });
  }

  Future<int> insertSaleLine({
    required int saleId,
    required int productId,
    required int quantityScaled,
    required int unitPriceMinor,
    required int lineTotalMinor,
    required TransactionContext tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.saleLines, <String, Object?>{
      'sale_id': saleId,
      'product_id': productId,
      'quantity': quantityScaled,
      'unit_price_minor': unitPriceMinor,
      'line_total_minor': lineTotalMinor,
    });
  }

  Future<Map<String, Object?>?> getSaleRowById(
    int saleId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT
        s.id,
        s.invoice_number,
        s.occurred_at,
        s.created_by,
        u.display_name AS created_by_display_name,
        s.status,
        s.total_minor,
        s.created_at
      FROM ${DbTables.sales} s
      INNER JOIN ${DbTables.users} u ON u.id = s.created_by
      WHERE s.id = ?
      LIMIT 1
      ''',
      <Object?>[saleId],
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  Future<void> updateSaleStatus({
    required int saleId,
    required String statusDbValue,
    required TransactionContext tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    await executor.update(
      DbTables.sales,
      <String, Object?>{'status': statusDbValue},
      where: 'id = ?',
      whereArgs: <Object?>[saleId],
    );
  }

  Future<List<Map<String, Object?>>> getSales({
    String? searchQuery,
    String? dateStartIso,
    String? dateEndIso,
    String? statusDbValue,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    final trimmedSearch = searchQuery?.trim();
    if (trimmedSearch != null && trimmedSearch.isNotEmpty) {
      whereClauses.add('invoice_number LIKE ?');
      whereArgs.add('%$trimmedSearch%');
    }
    if (dateStartIso != null) {
      whereClauses.add('occurred_at >= ?');
      whereArgs.add(dateStartIso);
    }
    if (dateEndIso != null) {
      whereClauses.add('occurred_at <= ?');
      whereArgs.add(dateEndIso);
    }
    if (statusDbValue != null) {
      whereClauses.add('status = ?');
      whereArgs.add(statusDbValue);
    }

    final whereSql = whereClauses.isEmpty
        ? ''
        : 'WHERE ${whereClauses.join(' AND ')}';

    return executor.rawQuery(
      '''
      SELECT
        id,
        invoice_number,
        occurred_at,
        created_by,
        status,
        total_minor,
        created_at
      FROM ${DbTables.sales}
      $whereSql
      ORDER BY occurred_at DESC, id DESC
      LIMIT ? OFFSET ?
      ''',
      <Object?>[...whereArgs, limit, offset],
    );
  }

  Future<List<Map<String, Object?>>> getSaleLinesWithNames(
    int saleId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.rawQuery(
      '''
      SELECT
        sl.id,
        sl.sale_id,
        sl.product_id,
        sl.quantity,
        sl.unit_price_minor,
        sl.line_total_minor,
        p.name AS product_name,
        u.name AS unit_name
      FROM ${DbTables.saleLines} sl
      INNER JOIN ${DbTables.products} p ON p.id = sl.product_id
      INNER JOIN ${DbTables.units} u ON u.id = p.unit_id
      WHERE sl.sale_id = ?
      ORDER BY sl.id ASC
      ''',
      <Object?>[saleId],
    );
  }
}
