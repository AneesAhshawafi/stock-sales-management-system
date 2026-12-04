import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_filter.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/sale.dart';
import '../../domain/entities/sale_details.dart';
import '../../domain/entities/sale_filter.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Filter state for [SalesListScreen].
class SalesListFilterNotifier extends Notifier<SaleFilter> {
  @override
  SaleFilter build() => const SaleFilter();

  void setSearchQuery(String query) {
    final trimmed = query.trim();
    state = state.copyWith(
      searchQuery: trimmed.isEmpty ? null : trimmed,
      clearSearchQuery: trimmed.isEmpty,
    );
  }

  void setDate(DateTime? date) {
    state = state.copyWith(date: date, clearDate: date == null);
  }

  void reset() {
    state = const SaleFilter();
  }
}

final salesListFilterProvider =
    NotifierProvider<SalesListFilterNotifier, SaleFilter>(
      SalesListFilterNotifier.new,
    );

/// Loads filtered sales invoices for [SalesListScreen].
final salesListProvider = FutureProvider<List<Sale>>((ref) async {
  ref.watch(salesVersionProvider);
  final getSales = await ref.watch(getSalesUseCaseProvider.future);
  final filter = ref.watch(salesListFilterProvider);
  return getSales(filter: filter, limit: 100);
}, retry: _noRetry);

/// Loads detailed view model for [SaleDetailsScreen].
final saleDetailsProvider = FutureProvider.family<SaleDetails, int>((
  ref,
  saleId,
) async {
  ref.watch(salesVersionProvider);
  final getDetails = await ref.watch(getSaleDetailsUseCaseProvider.future);
  return getDetails(saleId);
}, retry: _noRetry);

/// Loads active `saleable` products ONLY for [CreateSaleScreen] (consumables
/// are strictly excluded per `docs/ui_ux_specification.md` §1 & §5).
final saleableActiveProductsProvider = FutureProvider<List<Product>>((
  ref,
) async {
  ref.watch(catalogVersionProvider);
  final getProducts = await ref.watch(getProductsUseCaseProvider.future);
  return getProducts(
    const ProductFilter(productType: ProductType.saleable, isActive: true),
  );
}, retry: _noRetry);

/// Refreshes sales presentation providers after posting or reversing a sale.
void invalidateSalesProviders(WidgetRef ref, {int? saleId}) {
  ref.read(salesVersionProvider.notifier).bump();
  ref.read(inventoryVersionProvider.notifier).bump();
  ref.read(cashboxVersionProvider.notifier).bump();
  ref.invalidate(salesListProvider);
  if (saleId != null) {
    ref.invalidate(saleDetailsProvider(saleId));
  }
}
