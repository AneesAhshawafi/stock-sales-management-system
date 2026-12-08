import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/product_stock_summary.dart';
import '../repositories/inventory_repository.dart';

/// Fetches derived current stock summaries for active (or all) products.
class GetStockSummariesUseCase {
  const GetStockSummariesUseCase(this._repository);

  final InventoryRepository _repository;

  Future<List<ProductStockSummary>> call({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    TransactionContext? tx,
  }) {
    return _repository.getStockSummaries(
      searchQuery: searchQuery?.trim(),
      activeOnly: activeOnly,
      warehouseId: warehouseId,
      tx: tx,
    );
  }
}
