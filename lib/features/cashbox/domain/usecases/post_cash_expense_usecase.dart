import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cashbox_validation_messages.dart';
import '../repositories/cashbox_repository.dart';

/// Validates and posts a cashbox expense (`amount > 0`, non-empty description).
class PostCashExpenseUseCase {
  const PostCashExpenseUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final CashboxRepository _repository;
  final Clock _clock;

  Future<CashLedgerEntry> call({
    required Money amount,
    required String description,
    DateTime? occurredAt,
    PendingDocumentDraft? documentDraft,
    bool adoptZeroOpeningIfMissing = false,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (!amount.isPositive) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBePositive,
      );
    }
    final trimmedDescription = description.trim();
    if (trimmedDescription.isEmpty) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.emptyExpenseDescription,
        code: 'empty_expense_description',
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

    return _repository.postExpense(
      amount: amount,
      occurredAt: occurredAt ?? _clock.now(),
      description: trimmedDescription,
      documentDraft: documentDraft,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}
