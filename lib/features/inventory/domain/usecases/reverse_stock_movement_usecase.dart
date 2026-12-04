import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/stock_movement.dart';
import '../repositories/inventory_repository.dart';
import 'resolve_active_user_id_usecase.dart';

/// Atomically reverses a posted stock movement by creating a compensating
/// `'correction'` movement (`reversed_id = movementId`).
class ReverseStockMovementUseCase {
  const ReverseStockMovementUseCase(
    this._repository, [
    this._clock = const SystemClock(),
  ]);

  final InventoryRepository _repository;
  final Clock _clock;

  Future<StockMovement> call({
    required int movementId,
    DateTime? occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (movementId <= 0) {
      throw const NotFoundFailure();
    }

    final resolvedUserId = await ResolveActiveUserIdUseCase(_repository)(
      createdByUserId: createdByUserId,
      tx: tx,
    );

    final trimmedReason = reason?.trim();
    return _repository.reverseMovement(
      movementId: movementId,
      occurredAt: occurredAt ?? _clock.now(),
      reason: (trimmedReason == null || trimmedReason.isEmpty)
          ? null
          : trimmedReason,
      createdByUserId: resolvedUserId,
      tx: tx,
    );
  }
}
