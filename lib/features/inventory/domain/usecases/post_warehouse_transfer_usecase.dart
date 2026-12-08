import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/stock_movement.dart';
import '../entities/stock_movement_line_input.dart';
import '../repositories/inventory_repository.dart';
import 'resolve_active_user_id_usecase.dart';
import 'stock_movement_validation.dart';

/// Posts an atomic inter-warehouse transfer («تحويل مخزني») moving one or more
/// products from [sourceWarehouseId] to [targetWarehouseId].
class PostWarehouseTransferUseCase {
  const PostWarehouseTransferUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final InventoryRepository _repository;
  final Clock _clock;

  Future<StockMovement> call({
    required int sourceWarehouseId,
    required int targetWarehouseId,
    required List<StockMovementLineInput> lines,
    DateTime? occurredAt,
    String? description,
    String? documentNumber,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    bool adoptZeroOpeningIfMissing = false,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    validateWarehouseId(sourceWarehouseId, message: 'اختر مخزن المصدر.');
    validateWarehouseId(targetWarehouseId, message: 'اختر مخزن الوجهة.');
    if (sourceWarehouseId == targetWarehouseId) {
      throw const ValidationFailure(
        message: 'يجب اختيار مخزن مصدر ومخزن وجهة مختلفين.',
        code: 'same_warehouse_transfer',
      );
    }
    final resolvedLines = resolveAndValidatePositiveLines(lines: lines);

    final resolvedUserId = await ResolveActiveUserIdUseCase(_repository)(
      createdByUserId: createdByUserId,
      tx: tx,
    );

    return _repository.postTransfer(
      sourceWarehouseId: sourceWarehouseId,
      targetWarehouseId: targetWarehouseId,
      lines: resolvedLines,
      occurredAt: occurredAt ?? _clock.now(),
      description: normalizeOptionalMovementText(description),
      documentNumber: normalizeOptionalMovementText(documentNumber),
      documentDrafts: documentDrafts,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}
