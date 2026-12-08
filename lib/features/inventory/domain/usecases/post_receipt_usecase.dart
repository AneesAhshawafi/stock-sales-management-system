import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/stock_movement.dart';
import '../entities/stock_movement_line_input.dart';
import '../repositories/inventory_repository.dart';
import 'resolve_active_user_id_usecase.dart';
import 'stock_movement_validation.dart';

/// Posts a single- or multi-product stock receipt (`quantity > 0`) into a
/// warehouse, enforcing `require_receipt_document`, zero-opening confirmation,
/// and atomic multi-document commitment.
class PostReceiptUseCase {
  const PostReceiptUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final InventoryRepository _repository;
  final Clock _clock;

  Future<StockMovement> call({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
    DateTime? occurredAt,
    int warehouseId = 1,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    bool adoptZeroOpeningIfMissing = false,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    validateWarehouseId(warehouseId);
    final resolvedLines = resolveAndValidatePositiveLines(
      productId: productId,
      quantity: quantity,
      lines: lines,
    );
    final resolvedDrafts = mergePendingDocumentDrafts(
      single: documentDraft,
      multiple: documentDrafts,
    );

    final resolvedUserId = await ResolveActiveUserIdUseCase(_repository)(
      createdByUserId: createdByUserId,
      tx: tx,
    );

    return _repository.postReceipt(
      productId: resolvedLines.first.productId,
      quantity: resolvedLines.first.quantity,
      lines: resolvedLines,
      occurredAt: occurredAt ?? _clock.now(),
      warehouseId: warehouseId,
      description: normalizeOptionalMovementText(description),
      documentNumber: normalizeOptionalMovementText(documentNumber),
      documentDraft: resolvedDrafts.isEmpty ? null : resolvedDrafts.first,
      documentDrafts: resolvedDrafts,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}
