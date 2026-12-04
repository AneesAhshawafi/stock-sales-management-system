import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Records the single cashbox opening balance (`amount >= 0`).
class PostCashOpeningBalanceUseCase {
  const PostCashOpeningBalanceUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final CashboxRepository _repository;
  final Clock _clock;

  Future<CashLedgerEntry> call({
    required Money amount,
    DateTime? occurredAt,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (!amount.isNonNegative) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBeNonNegative,
      );
    }
    if (createdByUserId != null && createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    final resolvedUserId =
        createdByUserId ?? await _repository.getActiveUserId(tx: tx);
    final trimmedDescription = description?.trim();

    return _repository.postOpeningBalance(
      amount: amount,
      occurredAt: occurredAt ?? _clock.now(),
      description: (trimmedDescription == null || trimmedDescription.isEmpty)
          ? null
          : trimmedDescription,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}
