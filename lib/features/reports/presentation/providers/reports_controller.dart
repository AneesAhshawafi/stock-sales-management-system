import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/di/reports_providers.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/providers/inventory_providers.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_filter.dart';

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/entities/report_product_type_filter.dart';
import '../../domain/entities/report_type.dart';

Duration? _noRetry(int retryCount, Object error) => null;

DateTime _normalizeDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);

/// Persistent filter state for [ReportsScreen], separated from
/// [reportsControllerProvider] so background data updates never reset the
/// user's chosen date range, warehouse, or selected products.
class ReportsFilterState {
  const ReportsFilterState({
    required this.fromDate,
    required this.toDate,
    required this.selectedType,
    this.warehouseId,
    this.productIds = const <int>{},
    this.productTypeFilter = ReportProductTypeFilter.all,
    this.useDefaultInventoryWarehouse = true,
  });

  final DateTime fromDate;
  final DateTime toDate;
  final ReportType selectedType;
  final int? warehouseId;
  final Set<int> productIds;
  final ReportProductTypeFilter productTypeFilter;
  final bool useDefaultInventoryWarehouse;

  bool get isSingleDay =>
      fromDate.year == toDate.year &&
      fromDate.month == toDate.month &&
      fromDate.day == toDate.day;

  ReportsFilterState copyWith({
    DateTime? fromDate,
    DateTime? toDate,
    ReportType? selectedType,
    int? warehouseId,
    bool clearWarehouseId = false,
    Set<int>? productIds,
    ReportProductTypeFilter? productTypeFilter,
    bool? useDefaultInventoryWarehouse,
  }) {
    return ReportsFilterState(
      fromDate: fromDate ?? this.fromDate,
      toDate: toDate ?? this.toDate,
      selectedType: selectedType ?? this.selectedType,
      warehouseId: clearWarehouseId ? null : (warehouseId ?? this.warehouseId),
      productIds: productIds ?? this.productIds,
      productTypeFilter: productTypeFilter ?? this.productTypeFilter,
      useDefaultInventoryWarehouse:
          useDefaultInventoryWarehouse ?? this.useDefaultInventoryWarehouse,
    );
  }
}

class ReportFilterNotifier extends Notifier<ReportsFilterState> {
  @override
  ReportsFilterState build() {
    final now = ref.read(clockProvider).now();
    final today = _normalizeDay(now);
    return ReportsFilterState(
      fromDate: today,
      toDate: today,
      selectedType: ReportType.dailyFinancial,
    );
  }

  void setSingleDate(DateTime date) {
    final normalized = _normalizeDay(date);
    state = state.copyWith(fromDate: normalized, toDate: normalized);
  }

  void setFromDate(DateTime date) {
    final normalized = _normalizeDay(date);
    final adjustedTo = normalized.isAfter(state.toDate)
        ? normalized
        : state.toDate;
    state = state.copyWith(fromDate: normalized, toDate: adjustedTo);
  }

  void setToDate(DateTime date) {
    final normalized = _normalizeDay(date);
    final adjustedFrom = normalized.isBefore(state.fromDate)
        ? normalized
        : state.fromDate;
    state = state.copyWith(fromDate: adjustedFrom, toDate: normalized);
  }

  void setDateRange(DateTime fromDate, DateTime toDate) {
    final normFrom = _normalizeDay(fromDate);
    final normTo = _normalizeDay(toDate);
    if (normFrom.isAfter(normTo)) {
      state = state.copyWith(fromDate: normTo, toDate: normFrom);
    } else {
      state = state.copyWith(fromDate: normFrom, toDate: normTo);
    }
  }

  void setReportType(ReportType type) {
    state = state.copyWith(selectedType: type);
  }

  void setWarehouseId(int? warehouseId) {
    state = state.copyWith(
      warehouseId: warehouseId,
      clearWarehouseId: warehouseId == null,
      useDefaultInventoryWarehouse: false,
    );
  }

  void setProductIds(Set<int> productIds) {
    state = state.copyWith(productIds: Set<int>.unmodifiable(productIds));
  }

  void setProductTypeFilter(ReportProductTypeFilter productTypeFilter) {
    state = state.copyWith(
      productTypeFilter: productTypeFilter,
      productIds: const <int>{},
    );
  }

  void clearProductIds() {
    state = state.copyWith(productIds: const <int>{});
  }

  void resetFilters() {
    final now = ref.read(clockProvider).now();
    final today = _normalizeDay(now);
    state = ReportsFilterState(
      fromDate: today,
      toDate: today,
      selectedType: state.selectedType,
      useDefaultInventoryWarehouse: true,
    );
  }
}

final reportFilterProvider =
    NotifierProvider<ReportFilterNotifier, ReportsFilterState>(
      ReportFilterNotifier.new,
    );

/// Loads active warehouses for the report warehouse selector.
final reportsWarehousesProvider = FutureProvider<List<Warehouse>>((ref) async {
  ref.watch(warehousesVersionProvider);
  final getWarehouses = await ref.watch(getWarehousesUseCaseProvider.future);
  return getWarehouses(isActive: true);
}, retry: _noRetry);

/// Loads active main (non-variant) products for the report product multi-select
/// filter. Stock balances are tracked on main products, and filtering by a main
/// product also matches sales of its variants.
final reportsFilterProductsProvider = FutureProvider<List<Product>>((
  ref,
) async {
  ref.watch(catalogVersionProvider);
  final getProducts = await ref.watch(getProductsUseCaseProvider.future);
  final products = await getProducts(const ProductFilter(isActive: true));
  return products.where((p) => !p.isVariant).toList(growable: false);
}, retry: _noRetry);

/// UI state for [ReportsScreen] holding the active filter, loaded report
/// snapshot, and PDF export progress.
class ReportsViewState {
  const ReportsViewState({
    required this.fromDate,
    required this.toDate,
    required this.selectedType,
    this.warehouseId,
    this.statsWarehouseId,
    this.productIds = const <int>{},
    this.productTypeFilter = ReportProductTypeFilter.all,
    this.financialReport,
    this.inventoryReport,
    this.isExporting = false,
  });

  final DateTime fromDate;
  final DateTime toDate;
  final ReportType selectedType;
  final int? warehouseId;
  final int? statsWarehouseId;
  final Set<int> productIds;
  final ReportProductTypeFilter productTypeFilter;
  final DailyFinancialReport? financialReport;
  final DailyInventoryReport? inventoryReport;
  final bool isExporting;

  DateTime get selectedDate => fromDate;

  bool get isSingleDay =>
      fromDate.year == toDate.year &&
      fromDate.month == toDate.month &&
      fromDate.day == toDate.day;

  ReportsViewState copyWith({
    DateTime? fromDate,
    DateTime? toDate,
    ReportType? selectedType,
    int? warehouseId,
    int? statsWarehouseId,
    Set<int>? productIds,
    ReportProductTypeFilter? productTypeFilter,
    DailyFinancialReport? financialReport,
    DailyInventoryReport? inventoryReport,
    bool? isExporting,
    bool clearReports = false,
  }) {
    return ReportsViewState(
      fromDate: fromDate ?? this.fromDate,
      toDate: toDate ?? this.toDate,
      selectedType: selectedType ?? this.selectedType,
      warehouseId: warehouseId ?? this.warehouseId,
      statsWarehouseId: statsWarehouseId ?? this.statsWarehouseId,
      productIds: productIds ?? this.productIds,
      productTypeFilter: productTypeFilter ?? this.productTypeFilter,
      financialReport: clearReports
          ? null
          : (financialReport ?? this.financialReport),
      inventoryReport: clearReports
          ? null
          : (inventoryReport ?? this.inventoryReport),
      isExporting: isExporting ?? this.isExporting,
    );
  }
}

final reportsControllerProvider =
    AsyncNotifierProvider<ReportsController, ReportsViewState>(
      ReportsController.new,
    );

class ReportsController extends AsyncNotifier<ReportsViewState> {
  @override
  Future<ReportsViewState> build() async {
    ref.watch(inventoryVersionProvider);
    ref.watch(cashboxVersionProvider);
    ref.watch(salesVersionProvider);
    ref.watch(settingsVersionProvider);
    ref.watch(warehousesVersionProvider);
    ref.watch(catalogVersionProvider);

    final filter = ref.watch(reportFilterProvider);
    final inventoryDefaultWarehouseId = ref.watch(
      selectedInventoryWarehouseIdProvider,
    );

    final resolvedStatsWarehouseId = filter.useDefaultInventoryWarehouse
        ? inventoryDefaultWarehouseId
        : filter.warehouseId;

    return _loadReport(
      filter: filter,
      statsWarehouseId: resolvedStatsWarehouseId,
    );
  }

  Future<ReportsViewState> _loadReport({
    required ReportsFilterState filter,
    required int? statsWarehouseId,
  }) async {
    switch (filter.selectedType) {
      case ReportType.dailyFinancial:
        final useCase = await ref.read(
          getDailyFinancialReportUseCaseProvider.future,
        );
        final report = await useCase(
          filter.fromDate,
          toDate: filter.toDate,
          productIds: filter.productIds,
          productTypeFilter: filter.productTypeFilter,
          statsWarehouseId: statsWarehouseId,
        );
        return ReportsViewState(
          fromDate: filter.fromDate,
          toDate: filter.toDate,
          selectedType: filter.selectedType,
          warehouseId: filter.warehouseId,
          statsWarehouseId: statsWarehouseId,
          productIds: filter.productIds,
          productTypeFilter: filter.productTypeFilter,
          financialReport: report,
        );
      case ReportType.dailyInventory:
        final useCase = await ref.read(
          getDailyInventoryReportUseCaseProvider.future,
        );
        // Until the user picks a scope explicitly, the inventory report
        // defaults to the main warehouse instead of "all warehouses".
        final inventoryWarehouseId = filter.useDefaultInventoryWarehouse
            ? Warehouse.defaultWarehouseId
            : filter.warehouseId;
        final report = await useCase(
          filter.fromDate,
          toDate: filter.toDate,
          warehouseId: inventoryWarehouseId,
          productIds: filter.productIds,
          productTypeFilter: filter.productTypeFilter,
        );
        return ReportsViewState(
          fromDate: filter.fromDate,
          toDate: filter.toDate,
          selectedType: filter.selectedType,
          warehouseId: inventoryWarehouseId,
          statsWarehouseId: statsWarehouseId,
          productIds: filter.productIds,
          productTypeFilter: filter.productTypeFilter,
          inventoryReport: report,
        );
    }
  }

  Future<void> setDate(DateTime date) async {
    ref.read(reportFilterProvider.notifier).setSingleDate(date);
  }

  Future<void> setFromDate(DateTime date) async {
    ref.read(reportFilterProvider.notifier).setFromDate(date);
  }

  Future<void> setToDate(DateTime date) async {
    ref.read(reportFilterProvider.notifier).setToDate(date);
  }

  Future<void> setDateRange(DateTime fromDate, DateTime toDate) async {
    ref.read(reportFilterProvider.notifier).setDateRange(fromDate, toDate);
  }

  Future<void> setReportType(ReportType type) async {
    ref.read(reportFilterProvider.notifier).setReportType(type);
  }

  Future<void> setWarehouseId(int? warehouseId) async {
    ref.read(reportFilterProvider.notifier).setWarehouseId(warehouseId);
  }

  Future<void> setProductIds(Set<int> productIds) async {
    ref.read(reportFilterProvider.notifier).setProductIds(productIds);
  }

  Future<void> setProductTypeFilter(
    ReportProductTypeFilter productTypeFilter,
  ) async {
    ref
        .read(reportFilterProvider.notifier)
        .setProductTypeFilter(productTypeFilter);
  }

  Future<void> clearProductIds() async {
    ref.read(reportFilterProvider.notifier).clearProductIds();
  }

  Future<void> resetFilters() async {
    ref.read(reportFilterProvider.notifier).resetFilters();
  }

  Future<void> refreshReport() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Uint8List> buildPreviewPdfBytes() async {
    final current = state.value ?? await future;
    if (current.isExporting) {
      throw StateError('Export already in progress');
    }

    state = AsyncData<ReportsViewState>(current.copyWith(isExporting: true));
    try {
      final exportUseCase = await ref.read(
        exportReportPdfUseCaseProvider.future,
      );
      return await exportUseCase(
        date: current.fromDate,
        toDate: current.toDate,
        warehouseId: current.selectedType == ReportType.dailyInventory
            ? current.warehouseId
            : null,
        productIds: current.productIds,
        productTypeFilter: current.productTypeFilter,
        statsWarehouseId: current.statsWarehouseId,
        type: current.selectedType,
        share: false,
      );
    } finally {
      final latest = state.value;
      if (latest != null) {
        state = AsyncData<ReportsViewState>(
          latest.copyWith(isExporting: false),
        );
      }
    }
  }

  Future<void> exportPdf() async {
    final current = state.value ?? await future;
    if (current.isExporting) return;

    state = AsyncData<ReportsViewState>(current.copyWith(isExporting: true));
    try {
      final exportUseCase = await ref.read(
        exportReportPdfUseCaseProvider.future,
      );
      await exportUseCase(
        date: current.fromDate,
        toDate: current.toDate,
        warehouseId: current.selectedType == ReportType.dailyInventory
            ? current.warehouseId
            : null,
        productIds: current.productIds,
        productTypeFilter: current.productTypeFilter,
        statsWarehouseId: current.statsWarehouseId,
        type: current.selectedType,
        share: true,
      );
    } finally {
      final latest = state.value;
      if (latest != null) {
        state = AsyncData<ReportsViewState>(
          latest.copyWith(isExporting: false),
        );
      }
    }
  }
}
