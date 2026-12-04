import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/stock_movement.dart';
import '../repositories/inventory_repository.dart';
import 'resolve_active_user_id_usecase.dart';

/// Posts a stock issue (`quantity > 0`), blocking negative balances and
/// committing any attached issue permit atomically.
class PostIssueUseCase {
  const PostIssueUseCase(this._repository, [this._clock = const SystemClock()]);

  final InventoryRepository _repository;
  final Clock _clock;

  Future<StockMovement> call({
    required int productId,
    required ScaledQuantity quantity,
    DateTime? occurredAt,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (productId <= 0) {
      throw const ValidationFailure(
        message: 'اختر المنتج.',
        code: 'product_required',
      );
    }
    if (!quantity.isPositive) {
      throw const InvalidQuantityFailure();
    }

    final resolvedUserId = await ResolveActiveUserIdUseCase(_repository)(
      createdByUserId: createdByUserId,
      tx: tx,
    );

    return _repository.postIssue(
      productId: productId,
      quantity: quantity,
      occurredAt: occurredAt ?? _clock.now(),
      description: _normalizeOptionalText(description),
      documentNumber: _normalizeOptionalText(documentNumber),
      documentDraft: documentDraft,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}

String? _normalizeOptionalText(String? input) {
  final trimmed = input?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}
