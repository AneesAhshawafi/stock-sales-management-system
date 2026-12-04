import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/stock_movement.dart';
import '../repositories/inventory_repository.dart';

/// Atomically reverses the `'sale'` stock movement linked to [saleId] inside
/// the caller's [TransactionContext].
class ReverseSaleStockMovementUseCase {
  const ReverseSaleStockMovementUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final InventoryRepository _repository;
  final Clock _clock;

  Future<StockMovement> call({
    required int saleId,
    DateTime? occurredAt,
    String? reason,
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

    final trimmedReason = reason?.trim();
    return _repository.reverseSaleStockMovement(
      saleId: saleId,
      occurredAt: occurredAt ?? _clock.now(),
      reason: (trimmedReason == null || trimmedReason.isEmpty)
          ? null
          : trimmedReason,
      createdByUserId: createdByUserId,
      tx: tx,
    );
  }
}
