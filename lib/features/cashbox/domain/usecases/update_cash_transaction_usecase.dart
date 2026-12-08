import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/cash_ledger_entry.dart';
import '../repositories/cashbox_repository.dart';

/// Directly edits a posted non-sale, non-correction cash transaction in-place
/// while guaranteeing the entire chronological timeline stays non-negative.
class UpdateCashTransactionUseCase {
  const UpdateCashTransactionUseCase(this._repository);

  final CashboxRepository _repository;

  Future<CashLedgerEntry> call({
    required int transactionId,
    required Money amount,
    required DateTime occurredAt,
    String? description,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    TransactionContext? tx,
  }) {
    if (transactionId <= 0) {
      throw const NotFoundFailure();
    }
    if (!amount.isNonNegative) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBeNonNegative,
      );
    }

    final trimmed = description?.trim();
    return _repository.updateCashTransaction(
      transactionId: transactionId,
      amount: amount,
      occurredAt: occurredAt,
      description: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      addedDocuments: addedDocuments,
      removedDocumentIds: removedDocumentIds,
      tx: tx,
    );
  }
}
