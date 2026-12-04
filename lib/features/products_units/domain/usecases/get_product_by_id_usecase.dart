import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/product.dart';
import '../repositories/products_repository.dart';

/// Loads a single product by its [productId], or `null` when absent.
class GetProductByIdUseCase {
  const GetProductByIdUseCase(this._productsRepository);

  final ProductsRepository _productsRepository;

  Future<Product?> call(int productId, {TransactionContext? tx}) {
    if (productId <= 0) {
      return Future<Product?>.value(null);
    }
    return _productsRepository.getById(productId, tx: tx);
  }
}
