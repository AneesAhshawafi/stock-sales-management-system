import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../repositories/cashbox_repository.dart';

/// Returns the current cashbox balance derived from posted/reversed ledger rows.
class GetCurrentCashBalanceUseCase {
  const GetCurrentCashBalanceUseCase(this._repository);

  final CashboxRepository _repository;

  Future<Money> call({TransactionContext? tx}) {
    return _repository.getCurrentBalance(tx: tx);
  }
}
