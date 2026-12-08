import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/stock_movement_line_input.dart';

/// Shared Pure-Dart validation helpers for inventory movement use cases.
void validateWarehouseId(int warehouseId, {String? message}) {
  if (warehouseId <= 0) {
    throw ValidationFailure(
      message: message ?? 'اختر المخزن.',
      code: 'warehouse_required',
    );
  }
}

/// Resolves either a legacy single `(productId, quantity)` pair or a
/// multi-product [lines] list and validates positive quantities without
/// duplicate products.
List<StockMovementLineInput> resolveAndValidatePositiveLines({
  int? productId,
  dynamic quantity,
  List<StockMovementLineInput>? lines,
}) {
  final effectiveLines =
      lines ??
      (productId != null && quantity != null
          ? <StockMovementLineInput>[
              StockMovementLineInput(productId: productId, quantity: quantity),
            ]
          : const <StockMovementLineInput>[]);

  if (effectiveLines.isEmpty) {
    throw const ValidationFailure(
      message: 'أضف منتجاً واحداً على الأقل.',
      code: 'empty_movement_lines',
    );
  }

  final seenProducts = <int>{};
  for (final line in effectiveLines) {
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
    if (!line.quantity.isPositive) {
      throw const InvalidQuantityFailure();
    }
  }
  return effectiveLines;
}

/// Merges optional single & list drafts into one deduplicated list.
List<PendingDocumentDraft> mergePendingDocumentDrafts({
  PendingDocumentDraft? single,
  List<PendingDocumentDraft> multiple = const <PendingDocumentDraft>[],
}) {
  if (single == null) {
    return multiple;
  }
  if (multiple.isEmpty) {
    return <PendingDocumentDraft>[single];
  }
  if (multiple.contains(single)) {
    return multiple;
  }
  return <PendingDocumentDraft>[single, ...multiple];
}

/// Trims optional movement text, returning `null` when empty.
String? normalizeOptionalMovementText(String? input) {
  final trimmed = input?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}
