import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/product.dart';
import '../entities/product_filter.dart';
import '../entities/product_type.dart';

/// Pure-Dart repository contract for products (`products` table).
abstract interface class ProductsRepository {
  /// Returns products matching [filter] with their unit display name.
  Future<List<Product>> getProducts(
    ProductFilter filter, {
    TransactionContext? tx,
  });

  /// Returns the product with [id] and its unit display name, or `null`.
  Future<Product?> getById(int id, {TransactionContext? tx});

  /// Persists a newly created product.
  Future<Product> create({
    required String name,
    required ProductType productType,
    required int unitId,
    required bool isActive,
    required DateTime createdAt,
    required DateTime updatedAt,
    Money? sellingPrice,
    ScaledQuantity? lowStockThreshold,
    int? parentProductId,
    TransactionContext? tx,
  });

  /// Updates an existing product identified by [id].
  Future<Product> update({
    required int id,
    required String name,
    required ProductType productType,
    required int unitId,
    required bool isActive,
    required DateTime updatedAt,
    Money? sellingPrice,
    ScaledQuantity? lowStockThreshold,
    int? parentProductId,
    TransactionContext? tx,
  });

  /// Updates [isActive] status for product [id].
  Future<Product> setActive({
    required int id,
    required bool isActive,
    required DateTime updatedAt,
    TransactionContext? tx,
  });

  /// Returns `true` when [id] is referenced in `stock_movement_lines` or
  /// `sale_lines`.
  Future<bool> isProductReferenced(int id, {TransactionContext? tx});

  /// Returns `true` when at least one product has [id] as its parent.
  Future<bool> hasVariants(int id, {TransactionContext? tx});

  /// Returns `true` when [id] has been sold in `sale_lines`.
  Future<bool> hasSaleLines(int id, {TransactionContext? tx});

  /// Deletes an unreferenced product; throws
  /// `CannotDeleteReferencedRecordFailure` if referenced by ledger lines.
  Future<void> deleteProduct(int id, {TransactionContext? tx});
}
