import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/product_stock_summary.dart';
import '../entities/sale_stock_deduction_line.dart';
import '../entities/stock_ledger_entry.dart';
import '../entities/stock_movement.dart';
import '../entities/stock_movement_type.dart';

/// Pure-Dart repository contract for stock balances, movements, reversals,
/// and sales inventory deductions (`stock_movements`, `stock_movement_lines`).
abstract interface class InventoryRepository {
  /// Returns derived product stock balances (`SUM(in) - SUM(out)` over
  /// `'posted'` and `'reversed'` movements) for `saleable` and `consumable`
  /// products.
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    TransactionContext? tx,
  });

  /// Returns the current derived stock balance for [productId].
  Future<ScaledQuantity> getProductBalance(
    int productId, {
    TransactionContext? tx,
  });

  /// Returns `true` when [productId] already has a posted or reversed
  /// `'opening'` stock movement.
  Future<bool> hasOpeningBalance(int productId, {TransactionContext? tx});

  /// Records the single `'opening'` stock movement (`quantity >= 0`) for
  /// [productId].
  ///
  /// Throws `DuplicateOpeningBalanceFailure(target: OpeningBalanceTarget.product)`
  /// if [productId] already has an opening balance.
  Future<StockMovement> postOpeningBalance({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Records a posted stock `'receipt'` (`quantity > 0`) for [productId].
  ///
  /// - Checks `app_settings.require_receipt_document`: when `'true'` and
  ///   [documentDraft] is `null`, throws `ValidationFailure`.
  /// - If [productId] has no opening balance and [adoptZeroOpeningIfMissing] is
  ///   `false`, throws `ZeroOpeningConfirmationRequiredFailure`.
  /// - When [adoptZeroOpeningIfMissing] is `true`, atomically records a `0`
  ///   `'opening'` movement before inserting the `'receipt'`.
  /// - Commits [documentDraft] inside the same SQLite transaction when present.
  Future<StockMovement> postReceipt({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Records a posted stock `'issue'` (`quantity > 0`) for [productId].
  ///
  /// Checks derived available stock inside the transaction and throws
  /// `InsufficientStockFailure` if `available < quantity`. Commits
  /// [documentDraft] inside the same transaction when present.
  Future<StockMovement> postIssue({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Deducts stock atomically inside a caller-owned [tx] for a posted sale
  /// invoice (`movement_type = 'sale'`, `direction = 'out'`, `sale_id = saleId`).
  ///
  /// Re-checks available balance per product inside [tx] and rejects
  /// `consumable` or inactive products.
  Future<StockMovement> recordSaleDeduction({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    String? description,
    required int createdByUserId,
    required TransactionContext tx,
  });

  /// Atomically reverses [movementId] by marking it `'reversed'` and inserting
  /// a compensating `'correction'` movement with opposite direction and
  /// `reversed_id = movementId`.
  ///
  /// Rejects already-reversed movements (`AlreadyReversedFailure`) and any
  /// reversal that would drive an affected product balance below zero
  /// (`InsufficientStockFailure`).
  Future<StockMovement> reverseMovement({
    required int movementId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Atomically reverses the `'sale'` stock movement linked to [saleId] inside
  /// the caller-owned [tx] during invoice cancellation/reversal.
  Future<StockMovement> reverseSaleStockMovement({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  });

  /// Queries posted/reversed stock movement history with creator display name,
  /// attached document (if any), and reversal lineage.
  Future<List<StockLedgerEntry>> getStockLedger({
    int? productId,
    StockMovementType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  });

  /// Reads `app_settings.require_receipt_document` (`true` only when `'true'`).
  Future<bool> isReceiptDocumentRequired({TransactionContext? tx});

  /// Resolves the active local user ID from `app_settings.active_user_id`,
  /// falling back to `1` (`LocalUser.defaultPrimaryUserId`).
  Future<int> resolveActiveUserId({TransactionContext? tx});
}
