import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/product_stock_summary.dart';
import '../providers/inventory_providers.dart';
import 'stock_issue_screen.dart';
import 'stock_ledger_screen.dart';
import 'stock_opening_screen.dart';
import 'stock_receipt_screen.dart';

/// Main inventory tab (`/stock`) displaying active saleable & consumable
/// products with derived balances, low-stock badges, search, and stock actions.
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(inventorySearchQueryProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final searchQuery = ref.watch(inventorySearchQueryProvider);
    final searchNotifier = ref.read(inventorySearchQueryProvider.notifier);
    final summariesAsync = ref.watch(stockSummariesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('المخزون')),
      body: Column(
        children: <Widget>[
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.card,
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    key: const Key('inventory_search_field'),
                    controller: _searchController,
                    onChanged: searchNotifier.setQuery,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'ابحث باسم المنتج...',
                      prefixIcon: const Icon(
                        LucideIcons.search,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      suffixIcon: searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'مسح البحث',
                              icon: const Icon(LucideIcons.x, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                searchNotifier.clear();
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: PrimaryButton(
                          label: 'توريد',
                          icon: LucideIcons.packagePlus,
                          isFullWidth: true,
                          onPressed: () =>
                              _openScreen(const StockReceiptScreen()),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: SecondaryButton(
                          label: 'تصريف',
                          icon: LucideIcons.packageMinus,
                          isFullWidth: true,
                          onPressed: () =>
                              _openScreen(const StockIssueScreen()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: SecondaryButton(
                          label: 'رصيد افتتاحي',
                          icon: LucideIcons.boxes,
                          isFullWidth: true,
                          onPressed: () =>
                              _openScreen(const StockOpeningScreen()),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: SecondaryButton(
                          label: 'سجل الحركات',
                          icon: LucideIcons.receiptText,
                          isFullWidth: true,
                          onPressed: () =>
                              _openScreen(const StockLedgerScreen()),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: summariesAsync.when(
              loading: () => const SingleChildScrollView(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.boxes,
                  title: 'جاري تحميل أرصدة المخزون...',
                ),
              ),
              error: (error, _) => SingleChildScrollView(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.alertTriangle,
                  title: 'تعذر تحميل المخزون',
                  description: error is AppFailure
                      ? error.message
                      : AppErrorMessages.unexpected,
                  actionLabel: 'إعادة المحاولة',
                  actionIcon: LucideIcons.refreshCw,
                  onAction: () => ref.invalidate(stockSummariesProvider),
                ),
              ),
              data: (summaries) {
                if (summaries.isEmpty) {
                  return SingleChildScrollView(
                    padding: AppSpacing.pagePadding,
                    child: searchQuery.trim().isNotEmpty
                        ? EmptyStateView(
                            icon: LucideIcons.search,
                            title: 'لا توجد منتجات مطابقة',
                            description:
                                'جرّب تعديل نص البحث للعثور على المنتج.',
                            actionLabel: 'مسح البحث',
                            actionIcon: LucideIcons.rotateCcw,
                            onAction: () {
                              _searchController.clear();
                              searchNotifier.clear();
                            },
                          )
                        : const EmptyStateView(
                            icon: LucideIcons.boxes,
                            title: 'لا توجد منتجات نشطة',
                            description: 'أضف منتجات من شاشة المنتجات للبدء في متابعة المخزون.',
                          ),
                  );
                }

                return ListView.separated(
                  padding: AppSpacing.pagePadding,
                  itemCount: summaries.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final summary = summaries[index];
                    return _ProductStockCard(
                      summary: summary,
                      onTap: () => _openScreen(
                        StockLedgerScreen(
                          initialProductId: summary.productId,
                          initialProductName: summary.productName,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductStockCard extends StatelessWidget {
  const _ProductStockCard({required this.summary, required this.onTap});

  final ProductStockSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  summary.productName,
                  style: AppTypography.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SemanticBadge(
                label: summary.productType.labelAr,
                icon: summary.productType == ProductType.saleable
                    ? LucideIcons.shoppingCart
                    : LucideIcons.package,
                tone: summary.productType == ProductType.saleable
                    ? SemanticTone.info
                    : SemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Text(
                'الرصيد الحالي:',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '${summary.currentBalance.toDisplayString()} ${summary.unitName}',
                  style: AppTypography.numericMedium.copyWith(
                    color: summary.isLowStock
                        ? AppColors.warning
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (summary.isLowStock ||
              !summary.hasOpeningBalance ||
              summary.lowStockThreshold != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (summary.isLowStock) const SemanticBadge.lowStock(),
                if (!summary.hasOpeningBalance)
                  const SemanticBadge(
                    label: 'بدون رصيد افتتاحي',
                    icon: LucideIcons.alertTriangle,
                    tone: SemanticTone.neutral,
                  ),
                if (summary.lowStockThreshold != null)
                  Text(
                    'حد التنبيه: ${summary.lowStockThreshold!.toDisplayString()} ${summary.unitName}',
                    style: AppTypography.asTabular(AppTypography.bodySmall),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
