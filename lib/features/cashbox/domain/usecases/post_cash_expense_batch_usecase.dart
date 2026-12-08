import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cash_outflow_batch_item_input.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Validates and atomically posts multiple independent cashbox expenses in a
/// single step.
class PostCashExpenseBatchUseCase {
  const PostCashExpenseBatchUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final CashboxRepository _repository;
  final Clock _clock;

  Future<List<CashLedgerEntry>> call({
    required List<CashOutflowBatchItemInput> items,
    DateTime? occurredAt,
    bool adoptZeroOpeningIfMissing = false,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (items.isEmpty) {
      throw const ValidationFailure(
        message: 'أضف عملية مصروف واحدة على الأقل.',
        code: 'empty_cash_batch',
      );
    }
    if (createdByUserId != null && createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    final normalizedItems = <CashOutflowBatchItemInput>[];
    for (final item in items) {
      if (!item.amount.isPositive) {
        throw const InvalidAmountFailure(
          message: AppErrorMessages.amountMustBePositive,
        );
      }
      final trimmedDesc = item.description?.trim() ?? '';
      if (trimmedDesc.isEmpty) {
        throw const ValidationFailure(
          message: CashboxValidationMessages.emptyExpenseDescription,
          code: 'empty_expense_description',
        );
      }
      normalizedItems.add(
        CashOutflowBatchItemInput(
          amount: item.amount,
          description: trimmedDesc,
          documentDrafts: item.documentDrafts,
        ),
      );
    }

    final resolvedUserId =
        createdByUserId ?? await _repository.getActiveUserId(tx: tx);

    return _repository.postExpenseBatch(
      items: normalizedItems,
      occurredAt: occurredAt ?? _clock.now(),
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}
