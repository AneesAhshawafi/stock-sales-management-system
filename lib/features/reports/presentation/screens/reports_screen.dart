import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/entities/report_product_balance.dart';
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
                effectiveWarehouseId: effectiveDropdownWarehouseId,
                warehouses: warehouses,
                products: products,
                isExporting: isExporting,
                onPickFromDate: () =>
                    _pickFromDate(context, ref, filter.fromDate),
                onPickToDate: () => _pickToDate(context, ref, filter.toDate),
                onTypeChanged: (type) => ref
                    .read(reportsControllerProvider.notifier)
                    .setReportType(type),
                onWarehouseChanged: (warehouseId) => ref
                    .read(reportsControllerProvider.notifier)
                    .setWarehouseId(warehouseId),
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
                onViewReport: () => _handlePreviewPdf(context, ref, filter),
                onExportPdf: () => _handleExport(context, ref),
              ),
              const SizedBox(height: AppSpacing.lg),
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
                      '${viewState.selectedType.name}_${IsoDate.formatDate(viewState.fromDate)}_${IsoDate.formatDate(viewState.toDate)}_${viewState.warehouseId}_${viewState.productIds.join(',')}',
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
    required this.effectiveWarehouseId,
    required this.warehouses,
    required this.products,
    required this.isExporting,
    required this.onPickFromDate,
    required this.onPickToDate,
    required this.onTypeChanged,
    required this.onWarehouseChanged,
    required this.onPickProducts,
    required this.onRemoveProduct,
    required this.onClearProducts,
    required this.onViewReport,
    required this.onExportPdf,
  });

  final ReportsFilterState filter;
  final int? effectiveWarehouseId;
  final List<Warehouse> warehouses;
  final List<Product> products;
  final bool isExporting;
  final VoidCallback onPickFromDate;
  final VoidCallback onPickToDate;
  final ValueChanged<ReportType> onTypeChanged;
  final ValueChanged<int?> onWarehouseChanged;
  final VoidCallback? onPickProducts;
  final ValueChanged<int> onRemoveProduct;
  final VoidCallback? onClearProducts;
  final VoidCallback onViewReport;
  final VoidCallback onExportPdf;

  @override
  Widget build(BuildContext context) {
    final fromDateStr = IsoDate.formatDate(filter.fromDate);
    final toDateStr = IsoDate.formatDate(filter.toDate);
    final productsById = <int, Product>{for (final p in products) p.id: p};

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('إعدادات التقرير', style: AppTypography.titleMedium),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: _DateRangeFieldButton(
                  key: const Key('reports_from_date_button'),
                  label: 'من تاريخ',
                  valueText: fromDateStr,
                  onTap: onPickFromDate,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _DateRangeFieldButton(
                  key: const Key('reports_to_date_button'),
                  label: 'إلى تاريخ',
                  valueText: filter.isSingleDay ? 'نفس اليوم' : toDateStr,
                  onTap: onPickToDate,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<ReportType>(
            showSelectedIcon: false,
            segments: const <ButtonSegment<ReportType>>[
              ButtonSegment<ReportType>(
                value: ReportType.dailyFinancial,
                label: Text('التقرير المالي اليومي'),
              ),
              ButtonSegment<ReportType>(
                value: ReportType.dailyInventory,
                label: Text('تقرير حركة المخزون اليومي'),
              ),
            ],
            selected: <ReportType>{filter.selectedType},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onTypeChanged(selection.first);
              }
            },
          ),
          if (warehouses.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<int?>(
              key: const Key('reports_warehouse_selector'),
              initialValue: effectiveWarehouseId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: filter.selectedType == ReportType.dailyFinancial
                    ? 'مخزن إحصائيات الباقي'
                    : 'المخزن',
                prefixIcon: const Icon(LucideIcons.warehouse, size: 18),
              ),
              items: <DropdownMenuItem<int?>>[
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('جميع المخازن'),
                ),
                for (final warehouse in warehouses)
                  DropdownMenuItem<int?>(
                    value: warehouse.id,
                    child: Text(warehouse.name),
                  ),
              ],
              onChanged: onWarehouseChanged,
            ),
          ],
          if (products.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('reports_filter_products_button'),
                    onPressed: onPickProducts,
                    icon: const Icon(LucideIcons.filter, size: 16),
                    label: Text(
                      filter.productIds.isEmpty
                          ? 'تصفية حسب المنتجات (الكل)'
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

class _DateRangeFieldButton extends StatelessWidget {
  const _DateRangeFieldButton({
    required this.label,
    required this.valueText,
    required this.onTap,
    super.key,
  });

  final String label;
  final String valueText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
      child: Container(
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
            Row(
              children: <Widget>[
                const Icon(
                  LucideIcons.calendar,
                  size: 14,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(label, style: AppTypography.bodySmall),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              valueText,
              style: AppTypography.asTabular(AppTypography.titleSmall)
                  .copyWith(color: AppColors.primary),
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
        if (data.endingProductBalances.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _EndingStockBalancesCard(
            endDate: data.effectiveEndDate,
            warehouseName: data.warehouseName,
            balances: data.endingProductBalances,
          ),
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
        if (data.endingProductBalances.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _EndingStockBalancesCard(
            endDate: data.effectiveEndDate,
            warehouseName: data.warehouseName,
            balances: data.endingProductBalances,
          ),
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
    return AppCard(
      key: const Key('reports_ending_stock_stats_card'),
      backgroundColor: AppColors.primarySurface,
      borderColor: AppColors.primary.withValues(alpha: 0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(LucideIcons.boxes, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'إحصائيات الباقي من المنتجات حتى $endDate$warehouseSuffix',
                  style: AppTypography.titleSmall.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (var i = 0; i < balances.length; i++) ...[
            if (i > 0) const Divider(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    balances[i].productName,
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${balances[i].remainingBalance.toDisplayString()} ${balances[i].unitName}',
                  style: AppTypography.asTabular(AppTypography.titleSmall)
                      .copyWith(
                        color:
                            balances[i].remainingBalance <= ScaledQuantity.zero
                            ? AppColors.danger
                            : AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ],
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
                    subtitle: product.unitName != null
                        ? Text(product.unitName!)
                        : null,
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
