import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../repositories/inventory_repository.dart';

/// Reads the current derived stock balance for a single product.
class GetProductBalanceUseCase {
  const GetProductBalanceUseCase(this._repository);

  final InventoryRepository _repository;

  Future<ScaledQuantity> call(
    int productId, {
    int? warehouseId,
    TransactionContext? tx,
  }) {
    if (productId <= 0) {
      throw const NotFoundFailure();
    }
    return _repository.getProductBalance(
      productId,
      warehouseId: warehouseId,
      tx: tx,
    );
  }
}
