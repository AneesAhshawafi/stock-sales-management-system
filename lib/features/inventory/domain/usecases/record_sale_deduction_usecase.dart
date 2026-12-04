import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/sale_stock_deduction_line.dart';
import '../entities/stock_movement.dart';
import '../repositories/inventory_repository.dart';

/// Atomically deducts stock for all lines of a posted sale invoice inside the
/// caller's [TransactionContext].
class RecordSaleDeductionUseCase {
  const RecordSaleDeductionUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final InventoryRepository _repository;
  final Clock _clock;

  Future<StockMovement> call({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    DateTime? occurredAt,
    String? description,
    required int createdByUserId,
    required TransactionContext tx,
  }) {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف الفاتورة غير صالح.',
        code: 'invalid_sale_id',
      );
    }
    if (createdByUserId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف المستخدم غير صالح.',
        code: 'invalid_user_id',
      );
    }
    if (lines.isEmpty) {
      throw const EmptyInvoiceFailure();
    }
    for (final line in lines) {
      if (line.productId <= 0) {
        throw const ValidationFailure(
          message: 'اختر المنتج.',
          code: 'product_required',
        );
      }
      if (!line.quantity.isPositive) {
        throw const InvalidQuantityFailure();
      }
    }

    final trimmedDesc = description?.trim();
    return _repository.recordSaleDeduction(
      saleId: saleId,
      lines: lines,
      occurredAt: occurredAt ?? _clock.now(),
      description: (trimmedDesc == null || trimmedDesc.isEmpty)
          ? null
          : trimmedDesc,
      createdByUserId: createdByUserId,
      tx: tx,
    );
  }
}
