import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../repositories/inventory_repository.dart';

/// Checks whether a product already has an `'opening'` stock movement.
class HasOpeningBalanceUseCase {
  const HasOpeningBalanceUseCase(this._repository);

  final InventoryRepository _repository;

  Future<bool> call(
    int productId, {
    int warehouseId = 1,
    TransactionContext? tx,
  }) {
    if (productId <= 0) {
      throw const NotFoundFailure();
    }
    return _repository.hasOpeningBalance(
      productId,
      warehouseId: warehouseId,
      tx: tx,
    );
  }
}
