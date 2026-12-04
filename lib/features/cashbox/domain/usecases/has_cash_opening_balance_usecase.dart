import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../repositories/cashbox_repository.dart';

/// Checks whether the single cashbox opening balance has been recorded.
class HasCashOpeningBalanceUseCase {
  const HasCashOpeningBalanceUseCase(this._repository);

  final CashboxRepository _repository;

  Future<bool> call({TransactionContext? tx}) {
    return _repository.hasOpeningBalance(tx: tx);
  }
}
