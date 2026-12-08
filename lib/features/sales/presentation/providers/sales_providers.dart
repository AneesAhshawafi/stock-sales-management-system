import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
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

/// Resolves the active [Warehouse] linked to sales via
/// `app_settings.sales_warehouse_id`.
final salesLinkedWarehouseProvider = FutureProvider<Warehouse>((ref) async {
  ref.watch(settingsVersionProvider);
  ref.watch(warehousesVersionProvider);
  final warehouseId = await ref.watch(salesWarehouseIdProvider.future);
  final getWarehouses = await ref.watch(getWarehousesUseCaseProvider.future);
  final warehouses = await getWarehouses();
  for (final warehouse in warehouses) {
    if (warehouse.id == warehouseId && warehouse.isActive) {
      return warehouse;
    }
  }
  for (final warehouse in warehouses) {
    if (warehouse.isDefault) {
      return warehouse;
    }
  }
  return Warehouse(
    id: warehouseId,
    name: 'المخزن الرئيسي',
    isDefault: true,
    isActive: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}, retry: _noRetry);

/// Loads active `saleable` product stock summaries in [warehouseId].
final salesWarehouseStockSummariesByIdProvider =
    FutureProvider.family<List<ProductStockSummary>, int>((
      ref,
      warehouseId,
    ) async {
      ref.watch(catalogVersionProvider);
      ref.watch(inventoryVersionProvider);
      ref.watch(warehousesVersionProvider);
      final getSummaries = await ref.watch(
        getStockSummariesUseCaseProvider.future,
      );
      final all = await getSummaries(
        activeOnly: true,
        warehouseId: warehouseId,
      );
      return all
          .where((s) => s.productType == ProductType.saleable)
          .toList(growable: false);
    }, retry: _noRetry);

/// Loads active `saleable` product stock summaries in the currently linked
/// sales warehouse (`sales_warehouse_id`).
final salesWarehouseStockSummariesProvider =
    FutureProvider<List<ProductStockSummary>>((ref) async {
      final warehouse = await ref.watch(salesLinkedWarehouseProvider.future);
      return ref.watch(
        salesWarehouseStockSummariesByIdProvider(warehouse.id).future,
      );
    }, retry: _noRetry);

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

/// Refreshes sales presentation providers after posting, editing, or reversing a
/// sale.
void invalidateSalesProviders(WidgetRef ref, {int? saleId}) {
  ref.read(salesVersionProvider.notifier).bump();
  ref.read(inventoryVersionProvider.notifier).bump();
  ref.read(cashboxVersionProvider.notifier).bump();
  ref.invalidate(salesListProvider);
  ref.invalidate(salesLinkedWarehouseProvider);
  ref.invalidate(salesWarehouseStockSummariesProvider);
  ref.invalidate(salesWarehouseStockSummariesByIdProvider);
  if (saleId != null) {
    ref.invalidate(saleDetailsProvider(saleId));
  }
}
