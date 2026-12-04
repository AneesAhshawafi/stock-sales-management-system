import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Atomically reverses a posted cashbox transaction and inserts a documented
/// `'correction'` entry with flipped cash direction.
class ReverseCashTransactionUseCase {
  const ReverseCashTransactionUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final CashboxRepository _repository;
  final Clock _clock;

  Future<CashLedgerEntry> call({
    required int transactionId,
    DateTime? occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (transactionId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidTransactionId,
        code: 'invalid_transaction_id',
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
    final trimmedReason = reason?.trim();

    return _repository.reverseCashTransaction(
      transactionId: transactionId,
      occurredAt: occurredAt ?? _clock.now(),
      reason: (trimmedReason == null || trimmedReason.isEmpty)
          ? null
          : trimmedReason,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}
