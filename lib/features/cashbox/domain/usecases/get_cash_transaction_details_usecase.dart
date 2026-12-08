import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../repositories/cashbox_repository.dart';

/// Fetches full chronological details and attachments for a single cash
/// transaction.
class GetCashTransactionDetailsUseCase {
  const GetCashTransactionDetailsUseCase(this._repository);

  final CashboxRepository _repository;

  Future<CashLedgerEntry?> call(int transactionId, {TransactionContext? tx}) {
    if (transactionId <= 0) {
      throw const NotFoundFailure();
    }
    return _repository.getCashTransactionDetails(transactionId, tx: tx);
  }
}
