import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Atomically updates the cashbox `'sale'` entry linked to [saleId] inside the
/// caller's [TransactionContext].
class UpdateSaleCashEntryUseCase {
  const UpdateSaleCashEntryUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final CashboxRepository _repository;
  final Clock _clock;

  Future<CashLedgerEntry> call({
    required int saleId,
    required Money newAmount,
    DateTime? occurredAt,
    String? description,
    required TransactionContext tx,
  }) {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidSaleId,
        code: 'invalid_sale_id',
      );
    }
    if (!newAmount.isPositive) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBePositive,
      );
    }

    final trimmedDesc = description?.trim();
    return _repository.updateSaleCashEntry(
      saleId: saleId,
      newAmount: newAmount,
      occurredAt: occurredAt ?? _clock.now(),
      description: (trimmedDesc == null || trimmedDesc.isEmpty)
          ? null
          : trimmedDesc,
      tx: tx,
    );
  }
}
