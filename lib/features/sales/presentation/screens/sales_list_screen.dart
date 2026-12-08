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
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';

import '../../domain/entities/sale.dart';
import '../providers/sales_providers.dart';
import '../sales_routes.dart';
import '../widgets/sales_back_button.dart';
import 'create_sale_screen.dart';
import 'sale_details_screen.dart';

/// Primary Sales tab (`/sales`): invoice list, linked sales warehouse indicator,
/// top available quantities strip for that warehouse, search by invoice number,
/// date filter, and prominent `#2563EB` «بيع جديد» button.
class SalesListScreen extends ConsumerStatefulWidget {
  const SalesListScreen({super.key});

  @override
  ConsumerState<SalesListScreen> createState() => _SalesListScreenState();
}

class _SalesListScreenState extends ConsumerState<SalesListScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreateSale() async {
    final created = await pushSalesScreen<bool>(
      context,
      routePath: SalesRoutes.newSale,
      fallbackBuilder: (_) => const CreateSaleScreen(),
    );
    if (!mounted) return;
    if (created == true) {
      invalidateSalesProviders(ref);
    }
  }

  Future<void> _openSaleDetails(int saleId) async {
    final changed = await pushSalesScreen<bool>(
      context,
      routePath: SalesRoutes.saleDetailsLocation(saleId),
      fallbackBuilder: (_) => SaleDetailsScreen(saleId: saleId),
    );
    if (!mounted) return;
    if (changed == true) {
      invalidateSalesProviders(ref, saleId: saleId);
    }
  }

  Future<void> _pickDate(DateTime? currentDate) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null || !mounted) return;
    ref.read(salesListFilterProvider.notifier).setDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(salesListFilterProvider);
    final salesAsync = ref.watch(salesListProvider);
    final warehouseAsync = ref.watch(salesLinkedWarehouseProvider);
    final stockSummariesAsync = ref.watch(salesWarehouseStockSummariesProvider);
    final linkedWarehouseName = warehouseAsync.value?.name ?? 'المخزن الرئيسي';

    return Scaffold(
      appBar: AppBar(title: const Text('المبيعات')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      key: const Key('sales_linked_warehouse_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySurface,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.controlRadius,
                        ),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.warehouse,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            'المخزن المرتبط: $linkedWarehouseName',
                            style: AppTypography.labelMedium.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                stockSummariesAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (summaries) {
                    if (summaries.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _SalesAvailableQuantitiesStrip(
                        warehouseName: linkedWarehouseName,
                        summaries: summaries,
                      ),
                    );
                  },
                ),
                PrimaryButton(
                  label: 'بيع جديد',
                  icon: LucideIcons.plus,
                  isFullWidth: true,
                  onPressed: _openCreateSale,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          hintText: 'بحث برقم الفاتورة (INV-...)',
                          prefixIcon: const Icon(LucideIcons.search, size: 18),
                          suffixIcon: (filter.searchQuery ?? '').isNotEmpty
                              ? IconButton(
                                  tooltip: 'مسح البحث',
                                  icon: const Icon(LucideIcons.x, size: 16),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref
                                        .read(salesListFilterProvider.notifier)
                                        .setSearchQuery('');
                                  },
                                )
                              : null,
                        ),
                        onChanged: (value) {
                          ref
                              .read(salesListFilterProvider.notifier)
                              .setSearchQuery(value);
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    SizedBox(
                      height: AppSpacing.minTouchTarget,
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(filter.date),
                        icon: const Icon(LucideIcons.calendar, size: 18),
                        label: Text(
                          filter.date != null
                              ? IsoDate.formatDate(filter.date!)
                              : 'التاريخ',
                        ),
                      ),
                    ),
                    if (filter.date != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      IconButton(
                        tooltip: 'إلغاء فلتر التاريخ',
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: () {
                          ref
                              .read(salesListFilterProvider.notifier)
                              .setDate(null);
                        },
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: salesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyStateView(
                icon: LucideIcons.alertTriangle,
                title: 'تعذر تحميل الفواتير',
                description: error is AppFailure ? error.message : '$error',
                actionLabel: 'إعادة المحاولة',
                onAction: () => ref.invalidate(salesListProvider),
              ),
              data: (sales) {
                if (sales.isEmpty) {
                  return EmptyStateView(
                    icon: LucideIcons.receiptText,
                    title: 'لا توجد فواتير',
                    description:
                        (filter.searchQuery != null || filter.date != null)
                        ? 'لا توجد فواتير مطابقة لمعايير البحث الحالية.'
                        : 'اضغط على «بيع جديد» لإنشاء أول فاتورة بيع.',
                    actionLabel:
                        (filter.searchQuery != null || filter.date != null)
                        ? 'مسح الفلاتر'
                        : 'بيع جديد',
                    onAction:
                        (filter.searchQuery != null || filter.date != null)
                        ? () {
                            _searchController.clear();
                            ref.read(salesListFilterProvider.notifier).reset();
                          }
                        : _openCreateSale,
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(salesListProvider);
                    ref.invalidate(salesLinkedWarehouseProvider);
                    ref.invalidate(salesWarehouseStockSummariesProvider);
                    await ref.read(salesListProvider.future);
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.xl,
                    ),
                    itemCount: sales.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final sale = sales[index];
                      return _SaleInvoiceCard(
                        sale: sale,
                        onTap: () => _openSaleDetails(sale.id),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesAvailableQuantitiesStrip extends StatelessWidget {
  const _SalesAvailableQuantitiesStrip({
    required this.warehouseName,
    required this.summaries,
  });

  final String warehouseName;
  final List<ProductStockSummary> summaries;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('sales_available_quantities_strip'),
      backgroundColor: AppColors.primarySurface,
      borderColor: AppColors.primary.withValues(alpha: 0.25),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Text(
            'المتوفر ($warehouseName):',
            style: AppTypography.labelMedium.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < summaries.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.sm),
                    _SalesStockChip(summary: summaries[i]),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesStockChip extends StatelessWidget {
  const _SalesStockChip({required this.summary});

  final ProductStockSummary summary;

  @override
  Widget build(BuildContext context) {
    final isDepleted = summary.currentBalance <= ScaledQuantity.zero;
    final borderColor = isDepleted
        ? AppColors.danger
        : (summary.isLowStock ? AppColors.warning : AppColors.border);
    final textColor = isDepleted
        ? AppColors.danger
        : (summary.isLowStock ? AppColors.warning : AppColors.textPrimary);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        '${summary.productName} • ${summary.currentBalance.toDisplayString()} ${summary.unitName}',
        style: AppTypography.asTabular(AppTypography.labelSmall)
            .copyWith(color: textColor),
      ),
    );
  }
}

class _SaleInvoiceCard extends StatelessWidget {
  const _SaleInvoiceCard({required this.sale, required this.onTap});

  final Sale sale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final invoiceLabel = sale.invoiceNumber ?? '#${sale.id}';
    final dateText =
        '${IsoDate.formatDate(sale.occurredAt)} • ${IsoDate.formatTimeHm(sale.occurredAt)}';
    final warehouseText = sale.warehouseName ?? 'المخزن الرئيسي';

    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  invoiceLabel,
                  style: AppTypography.titleMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '$dateText • $warehouseText',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (sale.isReversed)
                  const SemanticBadge(
                    label: 'معكوسة',
                    icon: LucideIcons.rotateCcw,
                    tone: SemanticTone.danger,
                  )
                else
                  const SemanticBadge.approved(),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                sale.total.format(),
                style: AppTypography.titleMedium.copyWith(
                  color: sale.isReversed
                      ? AppColors.textSecondary
                      : AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              const Icon(
                LucideIcons.chevronLeft,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
