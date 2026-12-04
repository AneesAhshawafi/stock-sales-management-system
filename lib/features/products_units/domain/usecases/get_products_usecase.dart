import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/product.dart';
import '../entities/product_filter.dart';
import '../repositories/products_repository.dart';

/// Queries products with optional search text, type filter, and active status.
class GetProductsUseCase {
  const GetProductsUseCase(this._productsRepository);

  final ProductsRepository _productsRepository;

  Future<List<Product>> call([
    ProductFilter filter = const ProductFilter(),
    TransactionContext? tx,
  ]) {
    final normalizedFilter = filter.copyWith(
      searchQuery: filter.searchQuery.trim(),
    );
    return _productsRepository.getProducts(normalizedFilter, tx: tx);
  }
}
