import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/product.dart';
import '../../domain/entities/product_type.dart';
import '../products_units_routes.dart';
import '../providers/products_providers.dart';
import '../widgets/products_units_back_button.dart';

/// Products catalog screen (`/products`) with search, type filters,
/// active/all toggle, status management, and navigation to add/edit forms.
class ProductsListScreen extends ConsumerStatefulWidget {
  const ProductsListScreen({super.key});

  @override
  ConsumerState<ProductsListScreen> createState() => _ProductsListScreenState();
}

class _ProductsListScreenState extends ConsumerState<ProductsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _busyProductIds = <int>{};

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(productFilterProvider).searchQuery;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetFilters() {
    _searchController.clear();
    ref.read(productFilterProvider.notifier).reset();
  }

  Future<void> _toggleProductActive(Product product) async {
    if (_busyProductIds.contains(product.id)) return;

    if (product.isActive) {
      final confirmed = await ConfirmActionDialog.show(
        context,
        title: 'تعطيل المنتج',
        message:
            'سيتم تعطيل "${product.name}" ولن يظهر في عمليات المخزون أو الفواتير الجديدة، مع بقاء السجلات السابقة محفوظة.',
        confirmLabel: 'تعطيل',
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() {
      _busyProductIds.add(product.id);
    });

    try {
      final updated = await ref
          .read(productsListProvider.notifier)
          .toggleActive(product);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isActive
                ? 'تم تفعيل المنتج "${updated.name}".'
                : 'تم تعطيل المنتج "${updated.name}".',
          ),
        ),
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) {
        setState(() {
          _busyProductIds.remove(product.id);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(productFilterProvider);
    final filterNotifier = ref.read(productFilterProvider.notifier);
    final productsAsync = ref.watch(productsListProvider);
    final hasActiveFilter =
        filter.searchQuery.trim().isNotEmpty ||
        filter.productType != null ||
        filter.isActive != true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('المنتجات'),
        leading: const ProductsUnitsBackButton(),
        actions: <Widget>[
          IconButton(
            tooltip: 'وحدات القياس',
            icon: const Icon(LucideIcons.ruler),
            onPressed: () => context.push(ProductsUnitsRoutes.units),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(ProductsUnitsRoutes.newProduct),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        elevation: 0,
        highlightElevation: 0,
        icon: const Icon(LucideIcons.plus),
        label: const Text('إضافة منتج'),
      ),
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
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  TextField(
                    controller: _searchController,
                    onChanged: filterNotifier.setSearchQuery,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'ابحث باسم المنتج...',
                      prefixIcon: const Icon(
                        LucideIcons.search,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      suffixIcon: filter.searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'مسح البحث',
                              icon: const Icon(LucideIcons.x, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                filterNotifier.setSearchQuery('');
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        _TypeFilterChip(
                          label: 'الكل',
                          selected: filter.productType == null,
                          onSelected: () => filterNotifier.setProductType(null),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _TypeFilterChip(
                          label: ProductType.saleable.filterLabelAr,
                          selected: filter.productType == ProductType.saleable,
                          onSelected: () => filterNotifier.setProductType(
                            ProductType.saleable,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _TypeFilterChip(
                          label: ProductType.consumable.filterLabelAr,
                          selected:
                              filter.productType == ProductType.consumable,
                          onSelected: () => filterNotifier.setProductType(
                            ProductType.consumable,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'النشطة فقط',
                          style: AppTypography.titleSmall,
                        ),
                      ),
                      Switch(
                        value: filter.isActive == true,
                        onChanged: filterNotifier.setActiveOnly,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: productsAsync.when(
              loading: () => const SingleChildScrollView(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.package,
                  title: 'جاري تحميل المنتجات...',
                ),
              ),
              error: (error, _) => SingleChildScrollView(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.alertTriangle,
                  title: 'تعذر تحميل المنتجات',
                  description: error is AppFailure
                      ? error.message
                      : AppErrorMessages.unexpected,
                  actionLabel: 'إعادة المحاولة',
                  actionIcon: LucideIcons.refreshCw,
                  onAction: () => ref.invalidate(productsListProvider),
                ),
              ),
              data: (products) {
                if (products.isEmpty) {
                  return SingleChildScrollView(
                    padding: AppSpacing.pagePadding,
                    child: hasActiveFilter
                        ? EmptyStateView(
                            icon: LucideIcons.search,
                            title: 'لا توجد نتائج مطابقة',
                            description: 'جرّب تعديل نص البحث أو نوع المنتج أو إظهار المنتجات المعطلة.',
                            actionLabel: 'إعادة ضبط التصفية',
                            actionIcon: LucideIcons.rotateCcw,
                            onAction: _resetFilters,
                          )
                        : EmptyStateView(
                            icon: LucideIcons.package,
                            title: 'لا توجد منتجات معرفة',
                            description: 'أضف البضائع القابلة للبيع والمستلزمات الاستهلاكية للبدء.',
                            actionLabel: 'إضافة منتج',
                            actionIcon: LucideIcons.plus,
                            onAction: () =>
                                context.push(ProductsUnitsRoutes.newProduct),
                          ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.lg,
                    96,
                  ),
                  itemCount: products.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final product = products[index];
                    return _ProductCard(
                      product: product,
                      isBusy: _busyProductIds.contains(product.id),
                      onEdit: () => context.push(
                        ProductsUnitsRoutes.editProduct(product.id),
                      ),
                      onToggleActive: () => _toggleProductActive(product),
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

class _TypeFilterChip extends StatelessWidget {
  const _TypeFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppColors.primarySurface,
      backgroundColor: AppColors.card,
      side: BorderSide(
        color: selected ? AppColors.primary : AppColors.border,
        width: 1,
      ),
      labelStyle: AppTypography.labelMedium.copyWith(
        color: selected ? AppColors.primary : AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => onSelected(),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.isBusy,
    required this.onEdit,
    required this.onToggleActive,
  });

  final Product product;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;

  @override
  Widget build(BuildContext context) {
    final unitDisplay = product.unitName ?? '#${product.unitId}';

    return AppCard(
      onTap: onEdit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(product.name, style: AppTypography.titleMedium),
              ),
              const SizedBox(width: AppSpacing.sm),
              SemanticBadge(
                label: product.productType.labelAr,
                icon: product.productType == ProductType.saleable
                    ? LucideIcons.shoppingCart
                    : LucideIcons.package,
                tone: product.productType == ProductType.saleable
                    ? SemanticTone.info
                    : SemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _MetaItem(icon: LucideIcons.ruler, text: 'الوحدة: $unitDisplay'),
              if (product.isVariant)
                _MetaItem(
                  icon: LucideIcons.gitBranch,
                  text:
                      'صنف فرعي من: ${product.parentProductName ?? '#${product.parentProductId}'}',
                  color: AppColors.primary,
                ),
              if (product.productType == ProductType.saleable &&
                  product.sellingPrice != null)
                _MetaItem(
                  icon: LucideIcons.tag,
                  text: 'سعر البيع: ${product.sellingPrice!.format()}',
                  color: AppColors.primary,
                  isNumeric: true,
                ),
              if (product.lowStockThreshold != null)
                _MetaItem(
                  icon: LucideIcons.alertTriangle,
                  text:
                      'حد التنبيه: ${product.lowStockThreshold!.toDisplayString()} $unitDisplay',
                  color: AppColors.warning,
                  isNumeric: true,
                ),
              if (!product.isActive)
                const SemanticBadge(
                  label: 'معطل',
                  icon: LucideIcons.ban,
                  tone: SemanticTone.danger,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: SecondaryButton(
                  label: 'تعديل',
                  icon: LucideIcons.pencil,
                  onPressed: isBusy ? null : onEdit,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: SecondaryButton(
                  label: product.isActive ? 'تعطيل' : 'تفعيل',
                  icon: product.isActive ? LucideIcons.ban : LucideIcons.check,
                  isLoading: isBusy,
                  onPressed: onToggleActive,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({
    required this.icon,
    required this.text,
    this.color = AppColors.textSecondary,
    this.isNumeric = false,
  });

  final IconData icon;
  final String text;
  final Color color;
  final bool isNumeric;

  @override
  Widget build(BuildContext context) {
    final style =
        (isNumeric ? AppTypography.numericBody : AppTypography.bodyMedium)
            .copyWith(color: color);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 15, color: color),
        const SizedBox(width: AppSpacing.xs),
        Flexible(child: Text(text, style: style)),
      ],
    );
  }
}
