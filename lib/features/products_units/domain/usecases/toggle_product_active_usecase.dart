import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/product.dart';
import '../repositories/products_repository.dart';

/// Enables or disables a product (`is_active`) instead of hard-deleting records
/// that may be referenced by stock or sales ledgers.
class ToggleProductActiveUseCase {
  const ToggleProductActiveUseCase(this._productsRepository, this._clock);

  final ProductsRepository _productsRepository;
  final Clock _clock;

  Future<Product> call({
    required int productId,
    bool? isActive,
    TransactionContext? tx,
  }) async {
    final existing = await _productsRepository.getById(productId, tx: tx);
    if (existing == null) {
      throw const NotFoundFailure();
    }

    final targetState = isActive ?? !existing.isActive;
    if (existing.isActive == targetState) {
      return existing;
    }

    return _productsRepository.setActive(
      id: productId,
      isActive: targetState,
      updatedAt: _clock.now(),
      tx: tx,
    );
  }
}
