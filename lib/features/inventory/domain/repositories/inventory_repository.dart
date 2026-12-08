import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/product_stock_summary.dart';
import '../entities/sale_stock_deduction_line.dart';
import '../entities/stock_ledger_entry.dart';
import '../entities/stock_movement.dart';
import '../entities/stock_movement_line_input.dart';
import '../entities/stock_movement_type.dart';

/// Pure-Dart repository contract for stock balances, movements, transfers,
/// edits, reversals, and sales inventory deductions
/// (`stock_movements`, `stock_movement_lines`).
abstract interface class InventoryRepository {
  /// Returns derived product stock balances (`SUM(in) - SUM(out)` over
  /// `'posted'` and `'reversed'` movements) for `saleable` and `consumable`
  /// products, optionally scoped to [warehouseId].
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    TransactionContext? tx,
  });

  /// Returns the current derived stock balance for [productId], optionally
  /// scoped to [warehouseId].
  Future<ScaledQuantity> getProductBalance(
    int productId, {
    int? warehouseId,
    TransactionContext? tx,
  });

  /// Returns `true` when [productId] already has a posted or reversed
  /// `'opening'` stock movement in [warehouseId].
  Future<bool> hasOpeningBalance(
    int productId, {
    int warehouseId = 1,
    TransactionContext? tx,
  });

  /// Records the single `'opening'` stock movement (`quantity >= 0`) for
  /// [productId] in [warehouseId].
  Future<StockMovement> postOpeningBalance({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Records a posted stock `'receipt'` (`quantity > 0`) for one or more lines
  /// into [warehouseId].
  ///
  /// Supports both legacy single-product (`productId` + `quantity`) and
  /// multi-product (`lines`) inputs as well as single or multiple attachments.
  Future<StockMovement> postReceipt({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Records a posted stock `'issue'` (`quantity > 0`) for one or more lines
  /// out of [warehouseId].
  Future<StockMovement> postIssue({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Records an atomic `'transfer'` («تحويل مخزني») moving [lines] from
  /// [sourceWarehouseId] to [targetWarehouseId].
  Future<StockMovement> postTransfer({
    required int sourceWarehouseId,
    required int targetWarehouseId,
    required List<StockMovementLineInput> lines,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    bool adoptZeroOpeningIfMissing = false,
    int? createdByUserId,
    TransactionContext? tx,
  });

  /// Deducts stock atomically inside a caller-owned [tx] for a posted sale
  /// invoice (`movement_type = 'sale'`, `direction = 'out'`, `sale_id = saleId`)
  /// from [warehouseId].
  Future<StockMovement> recordSaleDeduction({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    required int createdByUserId,
    required TransactionContext tx,
  });

  /// Atomically updates the posted `'sale'` stock movement linked to [saleId]
  /// inside the caller-owned [tx] while keeping every affected `(productId,
  /// warehouseId)` balance non-negative.
  Future<StockMovement> updateSaleStockMovement({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    required int warehouseId,
    String? description,
    required TransactionContext tx,
  });

  /// Atomically updates an existing posted non-sale, non-correction movement
  /// ([movementId]) in-place while guaranteeing all affected `(productId,
  /// warehouseId)` balances remain non-negative.
  Future<StockMovement> updateMovement({
    required int movementId,
    required int warehouseId,
    int? targetWarehouseId,
    required List<StockMovementLineInput> lines,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    bool adoptZeroOpeningIfMissing = false,
    TransactionContext? tx,
  });

  /// Returns full details (header, lines, warehouse names, attachments, lineage)
  /// for [movementId], or `null` when not found.
  Future<StockLedgerEntry?> getMovementDetails(
    int movementId, {
    TransactionContext? tx,
  });

  /// Atomically reverses [movementId] by marking it `'reversed'` and inserting
  /// a compensating `'correction'` movement with opposite direction and
  /// `reversed_id = movementId`.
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
  /// warehouse names, attached documents, and reversal lineage.
  Future<List<StockLedgerEntry>> getStockLedger({
    int? productId,
    int? warehouseId,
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
