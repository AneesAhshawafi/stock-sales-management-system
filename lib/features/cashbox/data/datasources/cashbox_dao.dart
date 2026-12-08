import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

/// SQLite Data Access Object for `cash_transactions`, joined user names, and
/// linked cashbox `documents`.
class CashboxDao {
  const CashboxDao(this._appDatabase);

  final AppDatabase _appDatabase;

  static const String _selectEntrySql =
      '''
    SELECT
      ct.id,
      ct.transaction_type,
      ct.direction,
      ct.occurred_at,
      ct.amount_minor,
      ct.description,
      ct.sale_id,
      ct.reversed_id,
      ct.balance_before_minor,
      ct.balance_after_minor,
      ct.created_by,
      u.display_name AS created_by_display_name,
      ct.status,
      ct.created_at,
      d.id AS doc_id,
      d.document_type AS doc_type,
      d.file_path AS doc_file_path,
      d.original_file_name AS doc_original_file_name,
      d.created_at AS doc_created_at
    FROM ${DbTables.cashTransactions} ct
    INNER JOIN ${DbTables.users} u ON u.id = ct.created_by
    LEFT JOIN ${DbTables.documents} d ON d.id = (
      SELECT d2.id
      FROM ${DbTables.documents} d2
      WHERE d2.cash_transaction_id = ct.id
      ORDER BY d2.id ASC
      LIMIT 1
    )
  ''';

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

  Future<int> queryCurrentBalanceMinor({TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery('''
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
    ''');
    if (rows.isEmpty) {
      return 0;
    }
    return (rows.single['balance_minor'] as int?) ?? 0;
  }

  Future<bool> hasOpeningBalance({TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery('''
      SELECT 1 AS has_opening
      FROM ${DbTables.cashTransactions}
      WHERE transaction_type = 'opening'
        AND status IN ('posted', 'reversed')
      LIMIT 1
    ''');
    return rows.isNotEmpty;
  }

  Future<List<Map<String, Object?>>> queryPostedTimeline({
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.rawQuery('''
      SELECT
        id,
        transaction_type,
        direction,
        occurred_at,
        amount_minor
      FROM ${DbTables.cashTransactions}
      WHERE status IN ('posted', 'reversed')
      ORDER BY occurred_at ASC, id ASC
    ''');
  }

  Future<List<Map<String, Object?>>> queryEntriesByIds(
    List<int> ids, {
    TransactionContext? tx,
  }) async {
    if (ids.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final executor = await _appDatabase.executorFor(tx);
    final rows = <Map<String, Object?>>[];
    const chunkSize = 500;
    for (var start = 0; start < ids.length; start += chunkSize) {
      final end = (start + chunkSize) > ids.length
          ? ids.length
          : start + chunkSize;
      final chunk = ids.sublist(start, end);
      final placeholders = List<String>.filled(chunk.length, '?').join(', ');
      final chunkRows = await executor.rawQuery('''
        $_selectEntrySql
        WHERE ct.id IN ($placeholders)
        ORDER BY ct.occurred_at ASC, ct.id ASC
      ''', chunk);
      rows.addAll(chunkRows);
    }
    return rows;
  }

  Future<Map<String, Object?>?> getRowById(
    int id, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      $_selectEntrySql
      WHERE ct.id = ?
      LIMIT 1
      ''',
      <Object?>[id],
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  Future<int?> findTransactionIdBySaleId(
    int saleId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.cashTransactions,
      columns: const <String>['id'],
      where: 'sale_id = ?',
      whereArgs: <Object?>[saleId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single['id'] as int?;
  }

  Future<bool> hasReversalFor(
    int transactionId, {
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.rawQuery(
      '''
      SELECT 1 AS has_reversal
      FROM ${DbTables.cashTransactions}
      WHERE reversed_id = ?
      LIMIT 1
      ''',
      <Object?>[transactionId],
    );
    return rows.isNotEmpty;
  }

  Future<int> insertTransaction({
    required String transactionTypeDbValue,
    required String directionDbValue,
    required String occurredAtIso,
    required int amountMinor,
    required String? description,
    required int? saleId,
    required int? reversedId,
    required int balanceBeforeMinor,
    required int balanceAfterMinor,
    required int createdByUserId,
    required String statusDbValue,
    required String createdAtIso,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.insert(DbTables.cashTransactions, <String, Object?>{
      'transaction_type': transactionTypeDbValue,
      'direction': directionDbValue,
      'occurred_at': occurredAtIso,
      'amount_minor': amountMinor,
      'description': description,
      'sale_id': saleId,
      'reversed_id': reversedId,
      'balance_before_minor': balanceBeforeMinor,
      'balance_after_minor': balanceAfterMinor,
      'created_by': createdByUserId,
      'status': statusDbValue,
      'created_at': createdAtIso,
    });
  }

  Future<int> markAsReversed(int id, {TransactionContext? tx}) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.cashTransactions,
      const <String, Object?>{'status': 'reversed'},
      where: 'id = ? AND status = ?',
      whereArgs: <Object?>[id, 'posted'],
    );
  }

  Future<int> updateTransaction({
    required int id,
    required String occurredAtIso,
    required int amountMinor,
    required String? description,
    required int balanceBeforeMinor,
    required int balanceAfterMinor,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.update(
      DbTables.cashTransactions,
      <String, Object?>{
        'occurred_at': occurredAtIso,
        'amount_minor': amountMinor,
        'description': description,
        'balance_before_minor': balanceBeforeMinor,
        'balance_after_minor': balanceAfterMinor,
      },
      where: 'id = ? AND status = ?',
      whereArgs: <Object?>[id, 'posted'],
    );
  }
}
