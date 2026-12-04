import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/product_stock_summary.dart';

/// Searchable product picker form field displaying product unit, optional
/// current balance, and optional opening balance indicator.
class StockProductPickerField extends StatelessWidget {
  const StockProductPickerField({
    required this.products,
    required this.selectedProductId,
    required this.onSelected,
    super.key,
    this.label = 'المنتج',
    this.hintText = 'اختر المنتج بالاسم',
    this.isRequired = true,
    this.showBalance = true,
    this.showOpeningStatus = false,
    this.allowFilterWithoutOpening = false,
    this.errorText,
    this.validator,
  });

  final List<ProductStockSummary> products;
  final int? selectedProductId;
  final ValueChanged<ProductStockSummary> onSelected;
  final String label;
  final String hintText;
  final bool isRequired;
  final bool showBalance;
  final bool showOpeningStatus;
  final bool allowFilterWithoutOpening;
  final String? errorText;
  final FormFieldValidator<int>? validator;

  ProductStockSummary? get _selectedProduct {
    if (selectedProductId == null) return null;
    for (final product in products) {
      if (product.productId == selectedProductId) return product;
    }
    return null;
  }

  Future<void> _openPicker(
    BuildContext context,
    FormFieldState<int> field,
  ) async {
    final chosen = await showModalBottomSheet<ProductStockSummary>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.cardRadiusLarge),
        ),
      ),
      builder: (_) => _ProductPickerModalSheet(
        products: products,
        selectedProductId: selectedProductId,
        showBalance: showBalance,
        showOpeningStatus: showOpeningStatus,
        allowFilterWithoutOpening: allowFilterWithoutOpening,
      ),
    );
    if (chosen == null) return;
    field.didChange(chosen.productId);
    onSelected(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedProduct;

    return FormField<int>(
      initialValue: selectedProductId,
      validator: validator,
      builder: (field) {
        final effectiveError = errorText ?? field.errorText;
        final borderColor = effectiveError != null
            ? AppColors.error
            : AppColors.border;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(child: Text(label, style: AppTypography.titleSmall)),
                if (isRequired) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '*',
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Material(
              color: AppColors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
                side: BorderSide(color: borderColor, width: 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('stock_product_picker_tap'),
                onTap: products.isEmpty
                    ? null
                    : () => _openPicker(context, field),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          LucideIcons.package,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: selected == null
                              ? Text(
                                  hintText,
                                  style: AppTypography.bodyMedium.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      '${selected.productName} (${selected.unitName})',
                                      style: AppTypography.bodyLarge,
                                    ),
                                    if (showBalance)
                                      Text(
                                        'الرصيد المتاح: ${selected.currentBalance.toDisplayString()} ${selected.unitName}',
                                        style: AppTypography.asTabular(
                                          AppTypography.bodySmall,
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                        const Icon(
                          LucideIcons.search,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (effectiveError != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                effectiveError,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ProductPickerModalSheet extends StatefulWidget {
  const _ProductPickerModalSheet({
    required this.products,
    required this.selectedProductId,
    required this.showBalance,
    required this.showOpeningStatus,
    required this.allowFilterWithoutOpening,
  });

  final List<ProductStockSummary> products;
  final int? selectedProductId;
  final bool showBalance;
  final bool showOpeningStatus;
  final bool allowFilterWithoutOpening;

  @override
  State<_ProductPickerModalSheet> createState() =>
      _ProductPickerModalSheetState();
}

class _ProductPickerModalSheetState extends State<_ProductPickerModalSheet> {
  final TextEditingController _searchController = TextEditingController();
  bool _onlyWithoutOpening = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final filtered = widget.products
        .where((item) {
          if (_onlyWithoutOpening && item.hasOpeningBalance) {
            return false;
          }
          if (query.isNotEmpty &&
              !item.productName.toLowerCase().contains(query)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'اختر المنتج',
                        style: AppTypography.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('product_picker_search_field'),
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم المنتج...',
                    prefixIcon: const Icon(
                      LucideIcons.search,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'مسح البحث',
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(LucideIcons.x, size: 18),
                          )
                        : null,
                  ),
                ),
                if (widget.allowFilterWithoutOpening) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'بدون رصيد افتتاحي فقط',
                          style: AppTypography.titleSmall,
                        ),
                      ),
                      Switch(
                        value: _onlyWithoutOpening,
                        onChanged: (value) {
                          setState(() {
                            _onlyWithoutOpening = value;
                          });
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: filtered.isEmpty
                      ? const EmptyStateView(
                          icon: LucideIcons.search,
                          title: 'لا توجد منتجات مطابقة',
                        )
                      : ListView.separated(
                          controller: scrollController,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            final isSelected =
                                item.productId == widget.selectedProductId;
                            return AppCard(
                              backgroundColor: isSelected
                                  ? AppColors.primarySurface
                                  : AppColors.card,
                              borderColor: isSelected
                                  ? AppColors.primary
                                  : AppColors.border,
                              onTap: () => Navigator.of(context).pop(item),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                          item.productName,
                                          style: AppTypography.titleMedium,
                                        ),
                                      ),
                                      if (isSelected)
                                        const Icon(
                                          LucideIcons.check,
                                          size: 18,
                                          color: AppColors.primary,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Wrap(
                                    spacing: AppSpacing.sm,
                                    runSpacing: AppSpacing.xs,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: <Widget>[
                                      Text(
                                        'الوحدة: ${item.unitName}',
                                        style: AppTypography.bodySmall,
                                      ),
                                      if (widget.showBalance)
                                        Text(
                                          'الرصيد المتاح: ${item.currentBalance.toDisplayString()} ${item.unitName}',
                                          style: AppTypography.asTabular(
                                            AppTypography.bodySmall.copyWith(
                                              color: AppColors.textPrimary,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      if (item.isLowStock)
                                        const SemanticBadge.lowStock(),
                                      if (widget.showOpeningStatus &&
                                          item.hasOpeningBalance)
                                        const SemanticBadge(
                                          label: 'مسجل مسبقاً',
                                          icon: LucideIcons.check,
                                          tone: SemanticTone.warning,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
