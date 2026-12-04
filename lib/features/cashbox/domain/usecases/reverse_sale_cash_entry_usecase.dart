import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Atomically reverses the cashbox entry associated with a posted sale inside
/// the caller's invoice-reversal transaction.
class ReverseSaleCashEntryUseCase {
  const ReverseSaleCashEntryUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final CashboxRepository _repository;
  final Clock _clock;

  Future<CashLedgerEntry> call({
    required int saleId,
    required int createdByUserId,
    required TransactionContext tx,
    DateTime? occurredAt,
    String? reason,
  }) async {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidSaleId,
        code: 'invalid_sale_id',
      );
    }
    if (createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    final trimmedReason = reason?.trim();
    return _repository.reverseSaleCashEntry(
      saleId: saleId,
      occurredAt: occurredAt ?? _clock.now(),
      reason: (trimmedReason == null || trimmedReason.isEmpty)
          ? null
          : trimmedReason,
      createdByUserId: createdByUserId,
      tx: tx,
    );
  }
}
