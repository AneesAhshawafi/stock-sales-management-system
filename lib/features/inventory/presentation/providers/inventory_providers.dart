import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';

import '../../domain/entities/product_stock_summary.dart';
import '../../domain/entities/stock_ledger_entry.dart';
import '../../domain/entities/stock_movement_type.dart';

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

/// Provides derived stock summaries for active `saleable` and `consumable`
/// products filtered by [inventorySearchQueryProvider].
final stockSummariesProvider = FutureProvider<List<ProductStockSummary>>((
  ref,
) async {
  ref.watch(catalogVersionProvider);
  ref.watch(inventoryVersionProvider);
  final query = ref.watch(inventorySearchQueryProvider);
  final getSummaries = await ref.watch(getStockSummariesUseCaseProvider.future);
  return getSummaries(searchQuery: query, activeOnly: true);
}, retry: _noRetry);

/// Provides unfiltered active products with current stock balance and opening
/// status for product pickers.
final activeStockProductsProvider = FutureProvider<List<ProductStockSummary>>((
  ref,
) async {
  ref.watch(catalogVersionProvider);
  ref.watch(inventoryVersionProvider);
  final getSummaries = await ref.watch(getStockSummariesUseCaseProvider.future);
  return getSummaries(activeOnly: true);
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
    this.type,
    this.day,
    this.limit = 100,
  });

  final int? productId;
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
            other.type == type &&
            other._normalizedDay == _normalizedDay &&
            other.limit == limit);
  }

  @override
  int get hashCode => Object.hash(productId, type, _normalizedDay, limit);
}

/// Provides stock movement ledger entries matching [filter].
final stockLedgerEntriesProvider =
    FutureProvider.family<List<StockLedgerEntry>, StockLedgerFilter>((
      ref,
      filter,
    ) async {
      ref.watch(inventoryVersionProvider);
      final getLedger = await ref.watch(getStockLedgerUseCaseProvider.future);
      return getLedger(
        productId: filter.productId,
        type: filter.type,
        day: filter.day,
        limit: filter.limit,
      );
    }, retry: _noRetry);

/// Invalidates all derived inventory summary and ledger providers after any
/// stock mutation.
void invalidateInventoryProviders(WidgetRef ref) {
  ref.read(inventoryVersionProvider.notifier).bump();
  ref.invalidate(stockSummariesProvider);
  ref.invalidate(activeStockProductsProvider);
  ref.invalidate(stockLedgerEntriesProvider);
}
