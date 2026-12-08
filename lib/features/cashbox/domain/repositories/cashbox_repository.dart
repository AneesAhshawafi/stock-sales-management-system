import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/cash_ledger_entry.dart';
import '../entities/cash_outflow_batch_item_input.dart';
import '../entities/cash_transaction_type.dart';

/// Pure-Dart repository contract for cashbox balances, postings, atomic
/// sale entries, documented reversals, and chronological ledger queries.
abstract interface class CashboxRepository {
  /// Reads the active local user ID from `app_settings` (`active_user_id`),
  /// falling back to `1` (`LocalUser.defaultPrimaryUserId`) when absent.
  Future<int> getActiveUserId({TransactionContext? tx});

  /// Returns the current cashbox balance derived from `cash_transactions`
  /// (`status IN ('posted', 'reversed')`): `SUM(in) - SUM(out)`.
  Future<Money> getCurrentBalance({TransactionContext? tx});

  /// Returns `true` when the single cashbox opening balance has already been
  /// recorded (`transaction_type = 'opening'` with `status IN ('posted', 'reversed')`).
  Future<bool> hasOpeningBalance({TransactionContext? tx});

  /// Records the single cashbox opening balance (`amount >= 0`).
  ///
  /// Throws [DuplicateOpeningBalanceFailure] with
  /// `target: OpeningBalanceTarget.cashbox` if an opening balance already exists.
  Future<CashLedgerEntry> postOpeningBalance({
    required Money amount,
    required DateTime occurredAt,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Posts a cashbox expense (`amount > 0`, non-empty [description]).
  ///
  /// Enforces the single-opening zero-adoption rule (`adoptZeroOpeningIfMissing`),
  /// non-negative cashbox balance (`InsufficientCashFailure`), and optionally
  /// commits [documentDraft] inside the same SQLite transaction.
  Future<CashLedgerEntry> postExpense({
    required Money amount,
    required DateTime occurredAt,
    required String description,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Posts multiple independent cashbox expenses atomically inside a single
  /// transaction.
  Future<List<CashLedgerEntry>> postExpenseBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Posts a cashbox-to-bank deposit (`amount > 0`).
  ///
  /// Enforces the single-opening zero-adoption rule (`adoptZeroOpeningIfMissing`),
  /// non-negative cashbox balance (`InsufficientCashFailure`), and optionally
  /// commits [documentDraft] or [documentDrafts] inside the same transaction.
  Future<CashLedgerEntry> postBankDeposit({
    required Money amount,
    required DateTime occurredAt,
    String? description,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Posts multiple independent bank deposits atomically inside a single
  /// transaction.
  Future<List<CashLedgerEntry>> postBankDepositBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Returns complete details (running balance, operator, all attachments) for
  /// [transactionId], or `null` when not found.
  Future<CashLedgerEntry?> getCashTransactionDetails(
    int transactionId, {
    TransactionContext? tx,
  });

  /// Atomically edits a posted non-sale, non-correction cash transaction
  /// ([transactionId]) in place while re-verifying the entire chronological
  /// timeline remains non-negative.
  Future<CashLedgerEntry> updateCashTransaction({
    required int transactionId,
    required Money amount,
    required DateTime occurredAt,
    String? description,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    TransactionContext? tx,
  });

  /// Records an automated cashbox `sale` (`direction = 'in'`) entry linked to
  /// [saleId] inside the caller's atomic SQLite [tx].
  Future<CashLedgerEntry> recordSaleCashEntry({
    required int saleId,
    required Money amount,
    required DateTime occurredAt,
    required String description,
    required int createdByUserId,
    required bool adoptZeroOpeningIfMissing,
    required TransactionContext tx,
  });

  /// Atomically updates the posted cashbox `'sale'` entry linked to [saleId]
  /// inside the caller's [tx] while verifying the entire chronological
  /// timeline remains non-negative.
  Future<CashLedgerEntry> updateSaleCashEntry({
    required int saleId,
    required Money newAmount,
    required DateTime occurredAt,
    String? description,
    required TransactionContext tx,
  });

  /// Atomically marks [transactionId] as `'reversed'` and appends a compensating
  /// `'correction'` entry with flipped direction.
  ///
  /// Rejects already-reversed entries (`AlreadyReversedFailure`) and reversals
  /// of `'in'` entries that would drive cashbox balance below zero
  /// (`InsufficientCashFailure`).
  Future<CashLedgerEntry> reverseCashTransaction({
    required int transactionId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Atomically reverses the cashbox entry linked to [saleId] inside the
  /// caller's [tx].
  Future<CashLedgerEntry> reverseSaleCashEntry({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  });

  /// Returns chronological cashbox ledger entries ordered deterministically by
  /// `(occurred_at ASC, id ASC)` with exact dynamically recomputed
  /// `balanceBefore` and `balanceAfter`, operator `display_name`, and optional
  /// `DocumentAttachment?`.
  Future<List<CashLedgerEntry>> getCashLedger({
    CashTransactionType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  });
}
