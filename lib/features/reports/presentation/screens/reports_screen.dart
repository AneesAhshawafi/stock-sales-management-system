import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/providers/inventory_providers.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/entities/report_product_balance.dart';
import '../../domain/entities/report_product_type_filter.dart';
import '../../domain/entities/report_type.dart';
import '../providers/reports_controller.dart';
import 'report_pdf_preview_screen.dart';

/// Primary Reports tab (`/reports`): custom `[fromDate]..[toDate]` date range,
/// warehouse scope / ending stock stats warehouse selector, product multi-filter,
/// report type selector, in-app PDF preview, and PDF export/share.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<void> _pickFromDate(
    BuildContext context,
    WidgetRef ref,
    DateTime currentFromDate,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentFromDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null) return;
    await ref.read(reportsControllerProvider.notifier).setFromDate(picked);
  }

  Future<void> _pickToDate(
    BuildContext context,
    WidgetRef ref,
    DateTime currentToDate,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentToDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null) return;
    await ref.read(reportsControllerProvider.notifier).setToDate(picked);
  }

  Future<void> _pickProductsFilter(
    BuildContext context,
    WidgetRef ref,
    List<Product> products,
    Set<int> selectedIds,
  ) async {
    final nextIds = await showDialog<Set<int>>(
      context: context,
      builder: (_) => _ProductFilterDialog(
        products: products,
        initialSelectedIds: selectedIds,
      ),
    );
    if (nextIds == null) return;
    await ref.read(reportsControllerProvider.notifier).setProductIds(nextIds);
  }

  Future<void> _handlePreviewPdf(
    BuildContext context,
    WidgetRef ref,
    ReportsFilterState filter,
  ) async {
    try {
      final bytes = await ref
          .read(reportsControllerProvider.notifier)
          .buildPreviewPdfBytes();
      if (!context.mounted) return;
      final periodTitle = filter.isSingleDay
          ? IsoDate.formatDate(filter.fromDate)
          : '${IsoDate.formatDate(filter.fromDate)} - ${IsoDate.formatDate(filter.toDate)}';
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ReportPdfPreviewScreen(
            title: '${filter.selectedType.arabicTitle} ($periodTitle)',
            pdfBytes: bytes,
            onShare: () => _handleExport(context, ref),
          ),
        ),
      );
    } on AppFailure catch (failure) {
      if (!context.mounted) return;
      AppSnackBarFeedback.showError(context, failure);
    } catch (_) {
      if (!context.mounted) return;
      AppSnackBarFeedback.showError(context, 'تعذر تجهيز معاينة PDF.');
    }
  }

  Future<void> _handleExport(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(reportsControllerProvider.notifier).exportPdf();
      if (!context.mounted) return;
      AppSnackBarFeedback.showSuccess(context, 'تم تجهيز ملف PDF بنجاح.');
    } on AppFailure catch (failure) {
      if (!context.mounted) return;
      AppSnackBarFeedback.showError(context, failure);
    } catch (_) {
      if (!context.mounted) return;
      AppSnackBarFeedback.showError(context, 'تعذر تصدير ملف PDF.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(reportFilterProvider);
    final reportAsync = ref.watch(reportsControllerProvider);
    final warehousesAsync = ref.watch(reportsWarehousesProvider);
    final productsAsync = ref.watch(reportsFilterProductsProvider);
    final inventoryDefaultWarehouseId = ref.watch(
      selectedInventoryWarehouseIdProvider,
    );

    final warehouses = warehousesAsync.value ?? const <Warehouse>[];
    final products = productsAsync.value ?? const <Product>[];
    final isExporting = reportAsync.value?.isExporting ?? false;

    final todayRaw = ref.read(clockProvider).now();
    final today = DateTime(todayRaw.year, todayRaw.month, todayRaw.day);
    final isDefaultDateRange =
        filter.isSingleDay &&
        filter.fromDate.year == today.year &&
        filter.fromDate.month == today.month &&
        filter.fromDate.day == today.day;

    final int? effectiveDropdownWarehouseId;
    if (filter.useDefaultInventoryWarehouse &&
        filter.selectedType == ReportType.dailyFinancial) {
      effectiveDropdownWarehouseId =
          warehouses.any((w) => w.id == inventoryDefaultWarehouseId)
          ? inventoryDefaultWarehouseId
          : null;
    } else {
      final requestedId =
          filter.useDefaultInventoryWarehouse &&
              filter.selectedType == ReportType.dailyInventory
          ? Warehouse.defaultWarehouseId
          : filter.warehouseId;
      effectiveDropdownWarehouseId = warehouses.any((w) => w.id == requestedId)
          ? requestedId
          : null;
    }

    final effectiveWarehouseName = effectiveDropdownWarehouseId == null
        ? 'جميع المخازن'
        : (warehouses
                  .where((w) => w.id == effectiveDropdownWarehouseId)
                  .firstOrNull
                  ?.name ??
              'المخزن #$effectiveDropdownWarehouseId');
    final isNonDefaultWarehouse =
        warehouses.isNotEmpty &&
        effectiveDropdownWarehouseId != Warehouse.defaultWarehouseId;
    final hasCustomFilters =
        !isDefaultDateRange ||
        isNonDefaultWarehouse ||
        filter.productIds.isNotEmpty ||
        filter.productTypeFilter != ReportProductTypeFilter.all;

    return AsyncOperationOverlay(
      isBusy: isExporting,
      busyLabel: 'جاري تجهيز ملف PDF...',
      child: Scaffold(
        appBar: AppBar(title: const Text('التقارير')),
        body: RefreshIndicator(
          onRefresh: () =>
              ref.read(reportsControllerProvider.notifier).refreshReport(),
          child: ListView(
            padding: AppSpacing.pagePadding,
            children: <Widget>[
              _ReportControlsCard(
                filter: filter,
                today: today,
                effectiveWarehouseId: effectiveDropdownWarehouseId,
                effectiveWarehouseName: effectiveWarehouseName,
                isNonDefaultWarehouse: isNonDefaultWarehouse,
                hasCustomFilters: hasCustomFilters,
                warehouses: warehouses,
                products: products,
                isExporting: isExporting,
                onPickFromDate: () =>
                    _pickFromDate(context, ref, filter.fromDate),
                onPickToDate: () => _pickToDate(context, ref, filter.toDate),
                onApplyDateRange: (from, to) => ref
                    .read(reportsControllerProvider.notifier)
                    .setDateRange(from, to),
                onTypeChanged: (type) => ref
                    .read(reportsControllerProvider.notifier)
                    .setReportType(type),
                onWarehouseChanged: (warehouseId) => ref
                    .read(reportsControllerProvider.notifier)
                    .setWarehouseId(warehouseId),
                onProductTypeFilterChanged: (productTypeFilter) => ref
                    .read(reportsControllerProvider.notifier)
                    .setProductTypeFilter(productTypeFilter),
                onPickProducts: products.isEmpty
                    ? null
                    : () => _pickProductsFilter(
                        context,
                        ref,
                        products,
                        filter.productIds,
                      ),
                onRemoveProduct: (productId) {
                  final next = Set<int>.of(filter.productIds)
                    ..remove(productId);
                  ref
                      .read(reportsControllerProvider.notifier)
                      .setProductIds(next);
                },
                onClearProducts: filter.productIds.isEmpty
                    ? null
                    : () => ref
                          .read(reportsControllerProvider.notifier)
                          .clearProductIds(),
                onResetFilters: hasCustomFilters
                    ? () => ref
                          .read(reportsControllerProvider.notifier)
                          .resetFilters()
                    : null,
                onViewReport: () => _handlePreviewPdf(context, ref, filter),
                onExportPdf: () => _handleExport(context, ref),
              ),
              const SizedBox(height: AppSpacing.md),
              _ActiveReportScopeBanner(
                filter: filter,
                warehouseName: effectiveWarehouseName,
                hasCustomFilters: hasCustomFilters,
                isNonDefaultWarehouse: isNonDefaultWarehouse,
                onResetFilters: hasCustomFilters
                    ? () => ref
                          .read(reportsControllerProvider.notifier)
                          .resetFilters()
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              reportAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => EmptyStateView(
                  icon: LucideIcons.alertTriangle,
                  title: 'تعذر تحميل التقرير',
                  description: error is AppFailure
                      ? error.message
                      : AppErrorMessages.unexpected,
                  actionLabel: 'إعادة المحاولة',
                  onAction: () => ref
                      .read(reportsControllerProvider.notifier)
                      .refreshReport(),
                ),
                data: (viewState) => MotionStateSwitcher(
                  child: KeyedSubtree(
                    key: ValueKey<String>(
                      '${viewState.selectedType.name}_${IsoDate.formatDate(viewState.fromDate)}_${IsoDate.formatDate(viewState.toDate)}_${viewState.warehouseId}_${viewState.productTypeFilter.name}_${viewState.productIds.join(',')}',
                    ),
                    child: viewState.selectedType == ReportType.dailyFinancial
                        ? _FinancialReportPreview(
                            report: viewState.financialReport,
                          )
                        : _InventoryReportPreview(
                            report: viewState.inventoryReport,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportControlsCard extends StatelessWidget {
  const _ReportControlsCard({
    required this.filter,
    required this.today,
    required this.effectiveWarehouseId,
    required this.effectiveWarehouseName,
    required this.isNonDefaultWarehouse,
    required this.hasCustomFilters,
    required this.warehouses,
    required this.products,
    required this.isExporting,
    required this.onPickFromDate,
    required this.onPickToDate,
    required this.onApplyDateRange,
    required this.onTypeChanged,
    required this.onWarehouseChanged,
    required this.onProductTypeFilterChanged,
    required this.onPickProducts,
    required this.onRemoveProduct,
    required this.onClearProducts,
    required this.onResetFilters,
    required this.onViewReport,
    required this.onExportPdf,
  });

  final ReportsFilterState filter;
  final DateTime today;
  final int? effectiveWarehouseId;
  final String effectiveWarehouseName;
  final bool isNonDefaultWarehouse;
  final bool hasCustomFilters;
  final List<Warehouse> warehouses;
  final List<Product> products;
  final bool isExporting;
  final VoidCallback onPickFromDate;
  final VoidCallback onPickToDate;
  final void Function(DateTime from, DateTime to) onApplyDateRange;
  final ValueChanged<ReportType> onTypeChanged;
  final ValueChanged<int?> onWarehouseChanged;
  final ValueChanged<ReportProductTypeFilter> onProductTypeFilterChanged;
  final VoidCallback? onPickProducts;
  final ValueChanged<int> onRemoveProduct;
  final VoidCallback? onClearProducts;
  final VoidCallback? onResetFilters;
  final VoidCallback onViewReport;
  final VoidCallback onExportPdf;

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final fromDateStr = IsoDate.formatDate(filter.fromDate);
    final toDateStr = IsoDate.formatDate(filter.toDate);
    final productsById = <int, Product>{for (final p in products) p.id: p};

    final yesterday = today.subtract(const Duration(days: 1));
    final last7Start = today.subtract(const Duration(days: 6));
    final monthStart = DateTime(today.year, today.month, 1);

    final isTodaySelected =
        _sameDay(filter.fromDate, today) && _sameDay(filter.toDate, today);
    final isYesterdaySelected =
        _sameDay(filter.fromDate, yesterday) &&
        _sameDay(filter.toDate, yesterday);
    final isLast7Selected =
        _sameDay(filter.fromDate, last7Start) && _sameDay(filter.toDate, today);
    final isMonthSelected =
        _sameDay(filter.fromDate, monthStart) && _sameDay(filter.toDate, today);

    final shortTypeLabel = filter.selectedType == ReportType.dailyFinancial
        ? 'التقرير المالي'
        : 'حركة المخزون';
    final periodText = filter.isSingleDay
        ? fromDateStr
        : '$fromDateStr ← $toDateStr';
    final productsSuffix = filter.productIds.isNotEmpty
        ? ' • ${filter.productIds.length} منتجات'
        : (filter.productTypeFilter != ReportProductTypeFilter.all
              ? ' • ${filter.productTypeFilter.arabicLabel}'
              : '');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'إعدادات التقرير',
                  style: AppTypography.titleMedium,
                ),
              ),
              if (onResetFilters != null)
                TextButton.icon(
                  onPressed: onResetFilters,
                  icon: const Icon(LucideIcons.rotateCcw, size: 15),
                  label: const Text('الافتراضي'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const _FilterStepHeader(number: '1', label: 'نوع التقرير'),
          const SizedBox(height: AppSpacing.xs),
          SegmentedButton<ReportType>(
            showSelectedIcon: false,
            segments: const <ButtonSegment<ReportType>>[
              ButtonSegment<ReportType>(
                value: ReportType.dailyFinancial,
                icon: Icon(LucideIcons.wallet, size: 16),
                label: Text('التقرير المالي'),
              ),
              ButtonSegment<ReportType>(
                value: ReportType.dailyInventory,
                icon: Icon(LucideIcons.boxes, size: 16),
                label: Text('حركة المخزون'),
              ),
            ],
            selected: <ReportType>{filter.selectedType},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onTypeChanged(selection.first);
              }
            },
          ),
          const SizedBox(height: AppSpacing.md),
          const _FilterStepHeader(number: '2', label: 'الفترة الزمنية'),
          const SizedBox(height: AppSpacing.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                _QuickFilterChip(
                  key: const Key('reports_quick_today_chip'),
                  label: 'اليوم',
                  selected: isTodaySelected,
                  onTap: () => onApplyDateRange(today, today),
                ),
                const SizedBox(width: AppSpacing.xs),
                _QuickFilterChip(
                  key: const Key('reports_quick_yesterday_chip'),
                  label: 'أمس',
                  selected: isYesterdaySelected,
                  onTap: () => onApplyDateRange(yesterday, yesterday),
                ),
                const SizedBox(width: AppSpacing.xs),
                _QuickFilterChip(
                  key: const Key('reports_quick_last7_chip'),
                  label: 'آخر 7 أيام',
                  selected: isLast7Selected,
                  onTap: () => onApplyDateRange(last7Start, today),
                ),
                const SizedBox(width: AppSpacing.xs),
                _QuickFilterChip(
                  key: const Key('reports_quick_month_chip'),
                  label: 'هذا الشهر',
                  selected: isMonthSelected,
                  onTap: () => onApplyDateRange(monthStart, today),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: _DateRangeFieldButton(
                  key: const Key('reports_from_date_button'),
                  label: 'من تاريخ',
                  valueText: fromDateStr,
                  highlighted: !isTodaySelected,
                  onTap: onPickFromDate,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _DateRangeFieldButton(
                  key: const Key('reports_to_date_button'),
                  label: 'إلى تاريخ',
                  valueText: toDateStr,
                  highlighted: !isTodaySelected,
                  onTap: onPickToDate,
                ),
              ),
            ],
          ),
          if (warehouses.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _FilterStepHeader(
              number: '3',
              label: filter.selectedType == ReportType.dailyFinancial
                  ? 'مخزن إحصائية الباقي'
                  : 'المخزن المطلوب',
            ),
            const SizedBox(height: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: isNonDefaultWarehouse
                    ? AppColors.warningSurface
                    : AppColors.background,
                borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
                border: Border.all(
                  color: isNonDefaultWarehouse
                      ? AppColors.warning
                      : AppColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (warehouses.length <= 4)
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: <Widget>[
                        for (final warehouse in warehouses)
                          _QuickFilterChip(
                            key: Key('reports_warehouse_chip_${warehouse.id}'),
                            label: warehouse.name,
                            icon: LucideIcons.warehouse,
                            selected: effectiveWarehouseId == warehouse.id,
                            selectedColor:
                                warehouse.id != Warehouse.defaultWarehouseId
                                ? AppColors.warning
                                : AppColors.primary,
                            selectedSurface:
                                warehouse.id != Warehouse.defaultWarehouseId
                                ? AppColors.warningSurface
                                : AppColors.primarySurface,
                            onTap: () => onWarehouseChanged(warehouse.id),
                          ),
                        _QuickFilterChip(
                          key: const Key('reports_warehouse_chip_all'),
                          label: 'جميع المخازن',
                          icon: LucideIcons.layers,
                          selected: effectiveWarehouseId == null,
                          selectedColor: AppColors.warning,
                          selectedSurface: AppColors.warningSurface,
                          onTap: () => onWarehouseChanged(null),
                        ),
                      ],
                    )
                  else
                    DropdownButtonFormField<int?>(
                      key: ValueKey<String>(
                        'reports_warehouse_selector_${filter.selectedType.name}_$effectiveWarehouseId',
                      ),
                      initialValue: effectiveWarehouseId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(LucideIcons.warehouse, size: 18),
                      ),
                      items: <DropdownMenuItem<int?>>[
                        for (final warehouse in warehouses)
                          DropdownMenuItem<int?>(
                            value: warehouse.id,
                            child: Text(warehouse.name),
                          ),
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('جميع المخازن'),
                        ),
                      ],
                      onChanged: onWarehouseChanged,
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    filter.selectedType == ReportType.dailyFinancial
                        ? 'القيود المالية عامة؛ اختيار المخزن يخص بطاقات الباقي أعلى التقرير فقط.'
                        : 'تُعرض حركات وأرصدة ($effectiveWarehouseName) فقط.',
                    style: AppTypography.bodySmall.copyWith(
                      color: isNonDefaultWarehouse
                          ? AppColors.warning
                          : AppColors.textSecondary,
                      fontWeight: isNonDefaultWarehouse
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          const _FilterStepHeader(number: '4', label: 'نطاق المنتجات'),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              _QuickFilterChip(
                key: const Key('reports_product_type_all'),
                label: ReportProductTypeFilter.all.arabicLabel,
                icon: LucideIcons.layers,
                selected:
                    filter.productIds.isEmpty &&
                    filter.productTypeFilter == ReportProductTypeFilter.all,
                onTap: () =>
                    onProductTypeFilterChanged(ReportProductTypeFilter.all),
              ),
              _QuickFilterChip(
                key: const Key('reports_product_type_saleable'),
                label: ReportProductTypeFilter.saleableOnly.arabicLabel,
                icon: LucideIcons.shoppingBag,
                selected:
                    filter.productIds.isEmpty &&
                    filter.productTypeFilter ==
                        ReportProductTypeFilter.saleableOnly,
                selectedColor: AppColors.warning,
                selectedSurface: AppColors.warningSurface,
                onTap: () => onProductTypeFilterChanged(
                  ReportProductTypeFilter.saleableOnly,
                ),
              ),
              _QuickFilterChip(
                key: const Key('reports_product_type_consumable'),
                label: ReportProductTypeFilter.consumableOnly.arabicLabel,
                icon: LucideIcons.package,
                selected:
                    filter.productIds.isEmpty &&
                    filter.productTypeFilter ==
                        ReportProductTypeFilter.consumableOnly,
                selectedColor: AppColors.warning,
                selectedSurface: AppColors.warningSurface,
                onTap: () => onProductTypeFilterChanged(
                  ReportProductTypeFilter.consumableOnly,
                ),
              ),
            ],
          ),
          if (products.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('reports_filter_products_button'),
                    onPressed: onPickProducts,
                    icon: const Icon(LucideIcons.filter, size: 16),
                    label: Text(
                      filter.productIds.isEmpty
                          ? 'تصفية حسب منتجات محددة (${filter.productTypeFilter.arabicLabel})'
                          : 'المنتجات المحددة (${filter.productIds.length})',
                    ),
                  ),
                ),
                if (onClearProducts != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  TextButton(
                    onPressed: onClearProducts,
                    child: const Text('مسح'),
                  ),
                ],
              ],
            ),
            if (filter.productIds.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  for (final id in filter.productIds)
                    InputChip(
                      label: Text(productsById[id]?.name ?? 'منتج #$id'),
                      onDeleted: () => onRemoveProduct(id),
                    ),
                ],
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: hasCustomFilters
                  ? AppColors.warningSurface
                  : AppColors.neutralSurface,
              borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  LucideIcons.info,
                  size: 14,
                  color: hasCustomFilters
                      ? AppColors.warning
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'جاهز للتصدير: $shortTypeLabel • $effectiveWarehouseName • $periodText$productsSuffix',
                    style: AppTypography.bodySmall.copyWith(
                      color: hasCustomFilters
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: PrimaryButton(
                  label: 'معاينة PDF',
                  icon: LucideIcons.fileText,
                  isLoading: isExporting,
                  onPressed: isExporting ? null : onViewReport,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: SecondaryButton(
                  label: 'تصدير / مشاركة PDF',
                  icon: LucideIcons.share2,
                  isLoading: isExporting,
                  onPressed: isExporting ? null : onExportPdf,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterStepHeader extends StatelessWidget {
  const _FilterStepHeader({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.primarySurface,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: AppTypography.labelMedium.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: AppTypography.labelMedium.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _QuickFilterChip extends StatelessWidget {
  const _QuickFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.selectedColor = AppColors.primary,
    this.selectedSurface = AppColors.primarySurface,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color selectedColor;
  final Color selectedSurface;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      avatar: icon == null
          ? null
          : Icon(
              icon,
              size: 14,
              color: selected ? selectedColor : AppColors.textSecondary,
            ),
      selected: selected,
      showCheckmark: false,
      selectedColor: selectedSurface,
      backgroundColor: AppColors.card,
      side: BorderSide(
        color: selected ? selectedColor : AppColors.border,
        width: selected ? 1.4 : 1,
      ),
      labelStyle: AppTypography.labelMedium.copyWith(
        color: selected ? selectedColor : AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _ActiveReportScopeBanner extends StatelessWidget {
  const _ActiveReportScopeBanner({
    required this.filter,
    required this.warehouseName,
    required this.hasCustomFilters,
    required this.isNonDefaultWarehouse,
    required this.onResetFilters,
  });

  final ReportsFilterState filter;
  final String warehouseName;
  final bool hasCustomFilters;
  final bool isNonDefaultWarehouse;
  final VoidCallback? onResetFilters;

  @override
  Widget build(BuildContext context) {
    final fromDateStr = IsoDate.formatDate(filter.fromDate);
    final toDateStr = IsoDate.formatDate(filter.toDate);
    final periodText = filter.isSingleDay
        ? fromDateStr
        : '$fromDateStr ← $toDateStr';
    final typeLabel = filter.selectedType == ReportType.dailyFinancial
        ? 'التقرير المالي'
        : 'حركة المخزون';

    final accent = hasCustomFilters ? AppColors.warning : AppColors.primary;
    final bg = hasCustomFilters
        ? AppColors.warningSurface
        : AppColors.primarySurface;

    return Container(
      key: const Key('reports_active_scope_banner'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                hasCustomFilters
                    ? LucideIcons.alertCircle
                    : LucideIcons.checkCircle2,
                size: 16,
                color: accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  hasCustomFilters
                      ? 'النطاق المعروض الآن (مفلتر)'
                      : 'النطاق المعروض الآن',
                  style: AppTypography.labelMedium.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onResetFilters != null)
                TextButton(
                  key: const Key('reports_reset_filters_button'),
                  onPressed: onResetFilters,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                  ),
                  child: const Text('إعادة ضبط'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              _ScopePill(
                icon: filter.selectedType == ReportType.dailyFinancial
                    ? LucideIcons.wallet
                    : LucideIcons.boxes,
                text: typeLabel,
                color: AppColors.textPrimary,
              ),
              _ScopePill(
                icon: LucideIcons.warehouse,
                text: warehouseName,
                color: isNonDefaultWarehouse
                    ? AppColors.warning
                    : AppColors.primary,
              ),
              _ScopePill(
                icon: LucideIcons.calendar,
                text: periodText,
                color: AppColors.textPrimary,
              ),
              if (filter.productIds.isNotEmpty)
                _ScopePill(
                  icon: LucideIcons.filter,
                  text: '${filter.productIds.length} منتجات محددة',
                  color: AppColors.warning,
                )
              else if (filter.productTypeFilter != ReportProductTypeFilter.all)
                _ScopePill(
                  icon: LucideIcons.filter,
                  text: filter.productTypeFilter.arabicLabel,
                  color: AppColors.warning,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScopePill extends StatelessWidget {
  const _ScopePill({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: AppTypography.asTabular(AppTypography.bodySmall).copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _DateRangeFieldButton extends StatelessWidget {
  const _DateRangeFieldButton({
    required this.label,
    required this.valueText,
    required this.onTap,
    this.highlighted = false,
    super.key,
  });

  final String label;
  final String valueText;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = highlighted ? AppColors.warning : AppColors.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: highlighted ? AppColors.warningSurface : AppColors.background,
          borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
          border: Border.all(
            color: highlighted ? AppColors.warning : AppColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(LucideIcons.calendar, size: 14, color: accent),
                const SizedBox(width: AppSpacing.xs),
                Text(label, style: AppTypography.bodySmall),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              valueText,
              style: AppTypography.asTabular(AppTypography.titleSmall)
                  .copyWith(color: accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinancialReportPreview extends StatelessWidget {
  const _FinancialReportPreview({required this.report});

  final DailyFinancialReport? report;

  @override
  Widget build(BuildContext context) {
    final data = report;
    if (data == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    ReportType.dailyFinancial.arabicTitle,
                    style: AppTypography.titleMedium,
                  ),
                  Text(
                    'العملة: ر.ي',
                    style: AppTypography.labelMedium.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'الفترة: ${data.periodLabel}',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              if (data.isProductFiltered)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    _SummaryChip(
                      label: 'مبيعات المنتجات المحددة',
                      value: data.totalIncoming.format(),
                      color: AppColors.primary,
                    ),
                    _SummaryChip(
                      label: 'عدد الفواتير',
                      value: '${data.entries.length}',
                      color: AppColors.textPrimary,
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    _SummaryChip(
                      label: data.isSingleDay
                          ? 'رصيد بداية اليوم'
                          : 'رصيد بداية الفترة',
                      value: data.openingDayBalance.format(),
                      color: AppColors.textPrimary,
                    ),
                    _SummaryChip(
                      label: 'إجمالي الداخل',
                      value: data.totalIncoming.format(),
                      color: AppColors.incoming,
                    ),
                    _SummaryChip(
                      label: 'إجمالي الخارج',
                      value: data.totalOutgoing.format(),
                      color: AppColors.outgoing,
                    ),
                    _SummaryChip(
                      label: 'الرصيد النهائي',
                      value: data.closingBalance.format(),
                      color: AppColors.primary,
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (data.endingProductBalances.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _EndingStockBalancesCard(
            endDate: data.effectiveEndDate,
            warehouseName: data.warehouseName,
            balances: data.endingProductBalances,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (data.entries.isEmpty)
          const EmptyStateView(
            icon: LucideIcons.wallet,
            title: 'لا توجد عمليات مالية',
            description: 'لم تُسجل أي عمليات مالية مطابقة في هذه الفترة.',
          )
        else
          for (final entry in data.entries) ...<Widget>[
            _FinancialEntryCard(
              entry: entry,
              showBalances: !data.isProductFiltered,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _FinancialEntryCard extends StatelessWidget {
  const _FinancialEntryCard({required this.entry, required this.showBalances});

  final DailyFinancialEntry entry;
  final bool showBalances;

  @override
  Widget build(BuildContext context) {
    final isIncoming = entry.direction == CashDirection.inDirection;
    final typeLabel = entry.transactionType == CashTransactionType.sale
        ? 'مبيعات (${entry.operatorName})'
        : entry.transactionType.arabicLabel;
    final badge = switch (entry.transactionType) {
      CashTransactionType.sale => SemanticBadge(
        label: typeLabel,
        icon: LucideIcons.shoppingCart,
        tone: SemanticTone.info,
      ),
      _ =>
        isIncoming
            ? const SemanticBadge.cashIn()
            : const SemanticBadge.cashOut(),
    };
    final attachmentCount = entry.effectiveAttachmentPaths.length;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              badge,
              const SizedBox(width: AppSpacing.sm),
              Text(
                '${IsoDate.formatDate(entry.occurredAt)} • ${IsoDate.formatTimeHm(entry.occurredAt)}',
                style: AppTypography.bodySmall,
              ),
              const Spacer(),
              Text(
                '${isIncoming ? '+' : '-'}${entry.amount.format()}',
                style: AppTypography.titleSmall.copyWith(
                  color: isIncoming ? AppColors.incoming : AppColors.outgoing,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(entry.description, style: AppTypography.titleSmall),
          if (showBalances) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'الرصيد قبل: ${entry.balanceBefore.format()}  •  بعد: ${entry.balanceAfter.format()}',
              style: AppTypography.bodySmall,
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              Text(
                'المستخدم: ${entry.operatorName}',
                style: AppTypography.bodySmall,
              ),
              if (attachmentCount > 0) ...<Widget>[
                const Spacer(),
                SemanticBadge(
                  label: attachmentCount == 1
                      ? 'مستند مرفق'
                      : '$attachmentCount مستندات مرفقة',
                  icon: LucideIcons.fileImage,
                  tone: SemanticTone.info,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _InventoryReportPreview extends StatelessWidget {
  const _InventoryReportPreview({required this.report});

  final DailyInventoryReport? report;

  @override
  Widget build(BuildContext context) {
    final data = report;
    if (data == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      ReportType.dailyInventory.arabicTitle,
                      style: AppTypography.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'الفترة: ${data.periodLabel}'
                      '${data.warehouseName != null ? ' • ${data.warehouseName}' : ''}',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
              SemanticBadge(
                label: '${data.entries.length} حركة',
                icon: LucideIcons.boxes,
                tone: SemanticTone.info,
              ),
            ],
          ),
        ),
        if (data.endingProductBalances.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _EndingStockBalancesCard(
            endDate: data.effectiveEndDate,
            warehouseName: data.warehouseName,
            balances: data.endingProductBalances,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (data.entries.isEmpty)
          const EmptyStateView(
            icon: LucideIcons.boxes,
            title: 'لا توجد حركات مخزون',
            description: 'لم تُسجل أي حركات مخزون مطابقة في هذه الفترة.',
          )
        else
          for (final entry in data.entries) ...<Widget>[
            _InventoryEntryCard(entry: entry),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _InventoryEntryCard extends StatelessWidget {
  const _InventoryEntryCard({required this.entry});

  final DailyInventoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final isIncoming = entry.direction == MovementDirection.inDirection;
    final badge = switch (entry.movementType) {
      StockMovementType.sale => const SemanticBadge.sale(),
      _ =>
        isIncoming
            ? const SemanticBadge.incoming()
            : const SemanticBadge.outgoing(),
    };
    final attachmentCount = entry.effectiveAttachmentPaths.length;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              badge,
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(entry.productName, style: AppTypography.titleSmall),
              ),
              Text(
                '${isIncoming ? '+' : '-'}${entry.quantity.toDisplayString()} ${entry.unitName}',
                style: AppTypography.titleSmall.copyWith(
                  color: isIncoming ? AppColors.incoming : AppColors.outgoing,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(entry.description, style: AppTypography.bodyMedium),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              if (entry.movementId != null) ...<Widget>[
                Text(
                  'حركة #${entry.movementId}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: Text(
                  'المصدر: ${entry.sourceLabel}'
                  '${entry.warehouseName != null ? ' • ${entry.warehouseName}' : ''}',
                  style: AppTypography.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (attachmentCount > 0) ...<Widget>[
                const SizedBox(width: AppSpacing.xs),
                SemanticBadge(
                  label: attachmentCount == 1
                      ? 'مستند مرفق'
                      : '$attachmentCount مستندات مرفقة',
                  icon: LucideIcons.fileImage,
                  tone: SemanticTone.info,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _EndingStockBalancesCard extends StatelessWidget {
  const _EndingStockBalancesCard({
    required this.endDate,
    required this.warehouseName,
    required this.balances,
  });

  final String endDate;
  final String? warehouseName;
  final List<ReportProductBalance> balances;

  @override
  Widget build(BuildContext context) {
    final warehouseSuffix = warehouseName != null ? ' • $warehouseName' : '';
    return Column(
      key: const Key('reports_ending_stock_stats_card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(LucideIcons.boxes, size: 18, color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'الكميات المتبقية حتى $endDate$warehouseSuffix',
                style: AppTypography.titleSmall.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SemanticBadge(
              icon: LucideIcons.boxes,
              label: '${balances.length} أصناف',
              tone: SemanticTone.info,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 320;
            final spacing = AppSpacing.sm;
            final cardWidth = twoColumns
                ? (constraints.maxWidth - spacing) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: <Widget>[
                for (final item in balances)
                  SizedBox(
                    width: cardWidth,
                    child: _EndingBalanceTile(item: item),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _EndingBalanceTile extends StatelessWidget {
  const _EndingBalanceTile({required this.item});

  final ReportProductBalance item;

  @override
  Widget build(BuildContext context) {
    final qty = item.remainingBalance;
    final isEmpty = qty <= ScaledQuantity.zero;
    final isLow = !isEmpty && qty <= ScaledQuantity.fromInt(5);

    final Color bg;
    final Color border;
    final Color accent;
    final IconData icon;
    final String statusLabel;

    if (isEmpty) {
      bg = AppColors.errorSurface;
      border = AppColors.danger;
      accent = AppColors.danger;
      icon = LucideIcons.alertCircle;
      statusLabel = 'نفد المخزون';
    } else if (isLow) {
      bg = AppColors.warningSurface;
      border = AppColors.warning;
      accent = AppColors.warning;
      icon = LucideIcons.alertTriangle;
      statusLabel = 'رصيد منخفض';
    } else {
      bg = AppColors.secondarySurface;
      border = AppColors.secondary;
      accent = AppColors.secondary;
      icon = LucideIcons.packageCheck;
      statusLabel = 'متوفر';
    }

    return Container(
      key: Key('reports_ending_balance_card_${item.productId}'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(color: border.withValues(alpha: 0.55), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  statusLabel,
                  style: AppTypography.bodySmall.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.productName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.titleSmall.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${qty.toDisplayString()} ${item.unitName}',
            style: AppTypography.asTabular(AppTypography.titleMedium)
                .copyWith(color: accent, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: AppTypography.bodySmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTypography.titleSmall.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductFilterDialog extends StatefulWidget {
  const _ProductFilterDialog({
    required this.products,
    required this.initialSelectedIds,
  });

  final List<Product> products;
  final Set<int> initialSelectedIds;

  @override
  State<_ProductFilterDialog> createState() => _ProductFilterDialogState();
}

class _ProductFilterDialogState extends State<_ProductFilterDialog> {
  late final Set<int> _selected = Set<int>.of(widget.initialSelectedIds);
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final trimmed = _query.trim().toLowerCase();
    final visible = trimmed.isEmpty
        ? widget.products
        : widget.products
              .where((p) => p.name.toLowerCase().contains(trimmed))
              .toList(growable: false);

    return AlertDialog(
      title: const Text('تحديد المنتجات للتقرير'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'ابحث باسم المنتج...',
                prefixIcon: Icon(LucideIcons.search, size: 16),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: visible.length,
                itemBuilder: (context, index) {
                  final product = visible[index];
                  final checked = _selected.contains(product.id);
                  return CheckboxListTile(
                    value: checked,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(product.name),
                    subtitle: Text(
                      '${product.unitName ?? ''}'
                      '${product.unitName != null ? ' • ' : ''}'
                      '${product.productType == ProductType.saleable ? 'قابل للبيع' : 'استهلاكي'}',
                    ),
                    onChanged: (next) {
                      setState(() {
                        if (next == true) {
                          _selected.add(product.id);
                        } else {
                          _selected.remove(product.id);
                        }
                      });
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => setState(() => _selected.clear()),
          child: const Text('الكل'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop(Set<int>.unmodifiable(_selected)),
          child: const Text('تطبيق'),
        ),
      ],
    );
  }
}
