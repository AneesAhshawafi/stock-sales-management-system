import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cash_transaction_type.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Retrieves chronological cashbox ledger entries with exact running balances.
class GetCashLedgerUseCase {
  const GetCashLedgerUseCase(this._repository);

  final CashboxRepository _repository;

  Future<List<CashLedgerEntry>> call({
    CashTransactionType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async {
    if (limit < 0 || offset < 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidPagination,
        code: 'invalid_pagination',
      );
    }
    return _repository.getCashLedger(
      type: type,
      day: day,
      limit: limit,
      offset: offset,
      tx: tx,
    );
  }
}
