import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';

import '../../domain/entities/product_stock_summary.dart';
import '../../domain/entities/stock_ledger_entry.dart';
import '../../domain/entities/stock_movement_type.dart';
import '../../domain/entities/warehouse.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Holds the active search query on `InventoryScreen`.
class InventorySearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) {
    state = value;
  }

  void clear() {
    state = '';
  }
}

final inventorySearchQueryProvider =
    NotifierProvider<InventorySearchNotifier, String>(
      InventorySearchNotifier.new,
    );

/// Holds the currently selected warehouse ID in the Inventory tab (defaults to
/// the default main warehouse `#1`).
class SelectedInventoryWarehouseNotifier extends Notifier<int> {
  @override
  int build() => Warehouse.defaultWarehouseId;

  void setWarehouse(int warehouseId) {
    if (warehouseId > 0) {
      state = warehouseId;
    }
  }

  void resetToDefault() {
    state = Warehouse.defaultWarehouseId;
  }
}

final selectedInventoryWarehouseIdProvider =
    NotifierProvider<SelectedInventoryWarehouseNotifier, int>(
      SelectedInventoryWarehouseNotifier.new,
    );

/// Provides active warehouses for inventory switchers and pickers.
final inventoryWarehousesProvider = FutureProvider<List<Warehouse>>((
  ref,
) async {
  ref.watch(warehousesVersionProvider);
  final getWarehouses = await ref.watch(getWarehousesUseCaseProvider.future);
  return getWarehouses(isActive: true);
}, retry: _noRetry);

/// Provides derived stock summaries for active `saleable` and `consumable`
/// products scoped to [selectedInventoryWarehouseIdProvider] and filtered by
/// [inventorySearchQueryProvider].
final stockSummariesProvider = FutureProvider<List<ProductStockSummary>>((
  ref,
) async {
  ref.watch(catalogVersionProvider);
  ref.watch(inventoryVersionProvider);
  ref.watch(warehousesVersionProvider);
  final warehouseId = ref.watch(selectedInventoryWarehouseIdProvider);
  final query = ref.watch(inventorySearchQueryProvider);
  final getSummaries = await ref.watch(getStockSummariesUseCaseProvider.future);
  return getSummaries(
    searchQuery: query,
    activeOnly: true,
    warehouseId: warehouseId,
  );
}, retry: _noRetry);

/// Provides unfiltered active products with current stock balance and opening
/// status in the currently selected warehouse.
final activeStockProductsProvider = FutureProvider<List<ProductStockSummary>>((
  ref,
) async {
  ref.watch(catalogVersionProvider);
  ref.watch(inventoryVersionProvider);
  ref.watch(warehousesVersionProvider);
  final warehouseId = ref.watch(selectedInventoryWarehouseIdProvider);
  final getSummaries = await ref.watch(getStockSummariesUseCaseProvider.future);
  return getSummaries(activeOnly: true, warehouseId: warehouseId);
}, retry: _noRetry);

/// Provides active products with current balance & opening status for an
/// explicit [warehouseId] (used in forms where the user can change warehouse).
final warehouseStockProductsProvider =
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
      return getSummaries(activeOnly: true, warehouseId: warehouseId);
    }, retry: _noRetry);

/// Provides whether `app_settings.require_receipt_document` is enabled.
final isReceiptDocumentRequiredProvider = FutureProvider<bool>((ref) async {
  ref.watch(settingsVersionProvider);
  final useCase = await ref.watch(
    isReceiptDocumentRequiredUseCaseProvider.future,
  );
  return useCase();
}, retry: _noRetry);

/// Query filter for [stockLedgerEntriesProvider].
class StockLedgerFilter {
  const StockLedgerFilter({
    this.productId,
    this.warehouseId,
    this.type,
    this.day,
    this.limit = 100,
  });

  final int? productId;
  final int? warehouseId;
  final StockMovementType? type;
  final DateTime? day;
  final int limit;

  DateTime? get _normalizedDay {
    final current = day;
    if (current == null) return null;
    final local = current.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StockLedgerFilter &&
            other.productId == productId &&
            other.warehouseId == warehouseId &&
            other.type == type &&
            other._normalizedDay == _normalizedDay &&
            other.limit == limit);
  }

  @override
  int get hashCode =>
      Object.hash(productId, warehouseId, type, _normalizedDay, limit);
}

/// Provides stock movement ledger entries matching [filter].
final stockLedgerEntriesProvider =
    FutureProvider.family<List<StockLedgerEntry>, StockLedgerFilter>((
      ref,
      filter,
    ) async {
      ref.watch(inventoryVersionProvider);
      ref.watch(warehousesVersionProvider);
      final getLedger = await ref.watch(getStockLedgerUseCaseProvider.future);
      return getLedger(
        productId: filter.productId,
        warehouseId: filter.warehouseId,
        type: filter.type,
        day: filter.day,
        limit: filter.limit,
      );
    }, retry: _noRetry);

/// Provides full details for a single stock movement by `movementId`.
final stockMovementDetailsProvider =
    FutureProvider.family<StockLedgerEntry?, int>((ref, movementId) async {
      ref.watch(inventoryVersionProvider);
      ref.watch(warehousesVersionProvider);
      final getDetails = await ref.watch(
        getStockMovementDetailsUseCaseProvider.future,
      );
      return getDetails(movementId);
    }, retry: _noRetry);

/// Invalidates all derived inventory summary, details, and ledger providers
/// after any stock mutation.
void invalidateInventoryProviders(WidgetRef ref) {
  ref.read(inventoryVersionProvider.notifier).bump();
  ref.invalidate(stockSummariesProvider);
  ref.invalidate(activeStockProductsProvider);
  ref.invalidate(warehouseStockProductsProvider);
  ref.invalidate(stockLedgerEntriesProvider);
  ref.invalidate(stockMovementDetailsProvider);
}
