import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/stock_movement.dart';
import '../repositories/inventory_repository.dart';
import 'resolve_active_user_id_usecase.dart';

/// Records a product's single `'opening'` stock balance (`quantity >= 0`).
class PostOpeningBalanceUseCase {
  const PostOpeningBalanceUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final InventoryRepository _repository;
  final Clock _clock;

  Future<StockMovement> call({
    required int productId,
    required ScaledQuantity quantity,
    DateTime? occurredAt,
    int warehouseId = 1,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (productId <= 0) {
      throw const ValidationFailure(
        message: 'اختر المنتج.',
        code: 'product_required',
      );
    }
    if (warehouseId <= 0) {
      throw const ValidationFailure(
        message: 'اختر المخزن.',
        code: 'warehouse_required',
      );
    }
    if (quantity.isNegative) {
      throw const InvalidQuantityFailure(
        message: AppErrorMessages.quantityMustBeNonNegative,
      );
    }

    final resolvedUserId = await ResolveActiveUserIdUseCase(_repository)(
      createdByUserId: createdByUserId,
      tx: tx,
    );

    return _repository.postOpeningBalance(
      productId: productId,
      quantity: quantity,
      occurredAt: occurredAt ?? _clock.now(),
      warehouseId: warehouseId,
      description: _normalizeOptionalText(description),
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
