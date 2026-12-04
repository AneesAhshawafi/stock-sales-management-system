import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Records an automated cashbox `sale` entry inside a posted invoice's
/// atomic transaction. Manual cashbox UI never exposes standalone `sale` entry.
class RecordSaleCashEntryUseCase {
  const RecordSaleCashEntryUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final CashboxRepository _repository;
  final Clock _clock;

  Future<CashLedgerEntry> call({
    required int saleId,
    required Money amount,
    required String description,
    required int createdByUserId,
    required bool adoptZeroOpeningIfMissing,
    required TransactionContext tx,
    DateTime? occurredAt,
  }) async {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidSaleId,
        code: 'invalid_sale_id',
      );
    }
    if (!amount.isPositive) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBePositive,
      );
    }
    if (createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    final trimmedDescription = description.trim();
    return _repository.recordSaleCashEntry(
      saleId: saleId,
      amount: amount,
      occurredAt: occurredAt ?? _clock.now(),
      description: trimmedDescription.isEmpty
          ? 'مبيعات فاتورة #$saleId'
          : trimmedDescription,
      createdByUserId: createdByUserId,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      tx: tx,
    );
  }
}
