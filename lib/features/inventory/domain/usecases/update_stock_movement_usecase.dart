import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/stock_movement.dart';
import '../entities/stock_movement_line_input.dart';
import '../repositories/inventory_repository.dart';
import 'stock_movement_validation.dart';

/// Directly edits a posted non-sale, non-correction stock movement in place
/// while re-checking all affected `(productId, warehouseId)` balances.
class UpdateStockMovementUseCase {
  const UpdateStockMovementUseCase(this._repository);

  final InventoryRepository _repository;

  Future<StockMovement> call({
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
  }) {
    if (movementId <= 0) {
      throw const NotFoundFailure();
    }
    validateWarehouseId(warehouseId);
    if (targetWarehouseId != null) {
      validateWarehouseId(targetWarehouseId, message: 'اختر مخزن الوجهة.');
      if (targetWarehouseId == warehouseId) {
        throw const ValidationFailure(
          message: 'يجب اختيار مخزن مصدر ومخزن وجهة مختلفين.',
          code: 'same_warehouse_transfer',
        );
      }
    }
    if (lines.isEmpty) {
      throw const ValidationFailure(
        message: 'أضف منتجاً واحداً على الأقل.',
        code: 'empty_movement_lines',
      );
    }

    final seenProducts = <int>{};
    for (final line in lines) {
      if (line.productId <= 0) {
        throw const ValidationFailure(
          message: 'اختر المنتج.',
          code: 'product_required',
        );
      }
      if (!seenProducts.add(line.productId)) {
        throw const ValidationFailure(
          message: 'لا يمكن تكرار نفس المنتج في أكثر من سطر.',
          code: 'duplicate_product_line',
        );
      }
      if (line.quantity.isNegative) {
        throw const InvalidQuantityFailure(
          message: AppErrorMessages.quantityMustBeNonNegative,
        );
      }
    }

    return _repository.updateMovement(
      movementId: movementId,
      warehouseId: warehouseId,
      targetWarehouseId: targetWarehouseId,
      lines: lines,
      occurredAt: occurredAt,
      description: normalizeOptionalMovementText(description),
      documentNumber: normalizeOptionalMovementText(documentNumber),
      addedDocuments: addedDocuments,
      removedDocumentIds: removedDocumentIds,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      tx: tx,
    );
  }
}
