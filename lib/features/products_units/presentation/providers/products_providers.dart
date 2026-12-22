import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';

import '../../domain/entities/product.dart';
import '../../domain/entities/product_filter.dart';
import '../../domain/entities/product_type.dart';

/// Holds active search query, type chip filter, and active/all toggle state
/// for [ProductsListScreen].
class ProductFilterNotifier extends Notifier<ProductFilter> {
  @override
  ProductFilter build() => const ProductFilter(isActive: true);

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setProductType(ProductType? type) {
    state = state.copyWith(productType: type, clearProductType: type == null);
  }

  void setActiveOnly(bool activeOnly) {
    state = state.copyWith(
      isActive: activeOnly ? true : null,
      clearIsActive: !activeOnly,
    );
  }

  void reset() {
    state = const ProductFilter(isActive: true);
  }
}

final productFilterProvider =
    NotifierProvider<ProductFilterNotifier, ProductFilter>(
      ProductFilterNotifier.new,
    );

/// Manages filtered product results and product status toggles.
class ProductsListNotifier extends AsyncNotifier<List<Product>> {
  @override
  Future<List<Product>> build() async {
    ref.watch(catalogVersionProvider);
    final filter = ref.watch(productFilterProvider);
    final getProducts = await ref.watch(getProductsUseCaseProvider.future);
    return getProducts(filter);
  }

  /// Enables or disables [product] without deleting historical references.
  Future<Product> toggleActive(Product product) async {
    final toggleUseCase = await ref.read(
      toggleProductActiveUseCaseProvider.future,
    );
    final updated = await toggleUseCase(productId: product.id);
    ref.invalidateSelf();
    ref.invalidate(productDetailProvider(product.id));
    ref.read(catalogVersionProvider.notifier).bump();
    return updated;
  }
}

Duration? _noRetry(int retryCount, Object error) => null;

final productsListProvider =
    AsyncNotifierProvider<ProductsListNotifier, List<Product>>(
      ProductsListNotifier.new,
      retry: _noRetry,
    );

/// Loads a single product by ID for editing.
final productDetailProvider = FutureProvider.family<Product?, int>((
  ref,
  productId,
) async {
  final getById = await ref.watch(getProductByIdUseCaseProvider.future);
  return getById(productId);
}, retry: _noRetry);

/// Lists active standalone saleable products eligible to act as a parent
/// (general) product for variants.
final parentCandidateProductsProvider = FutureProvider<List<Product>>((
  ref,
) async {
  ref.watch(catalogVersionProvider);
  final getProducts = await ref.watch(getProductsUseCaseProvider.future);
  final allSaleable = await getProducts(
    const ProductFilter(productType: ProductType.saleable, isActive: true),
  );
  return allSaleable.where((p) => !p.isVariant).toList(growable: false);
}, retry: _noRetry);
