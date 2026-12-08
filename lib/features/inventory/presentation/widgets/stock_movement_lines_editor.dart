import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/product_stock_summary.dart';
import 'stock_product_picker_field.dart';

/// Mutable UI row state for building multi-product stock movements.
class EditableStockLine {
  EditableStockLine({this.productId, String initialQuantityText = ''})
    : quantityController = TextEditingController(text: initialQuantityText);

  int? productId;
  final TextEditingController quantityController;
  String? productError;

  void dispose() {
    quantityController.dispose();
  }
}

/// Shared multi-product line builder for Receipt, Issue, and Transfer forms.
class StockMovementLinesEditor extends StatelessWidget {
  const StockMovementLinesEditor({
    required this.lines,
    required this.products,
    required this.onAddLine,
    required this.onRemoveLine,
    required this.onProductChanged,
    super.key,
    this.showBalance = true,
    this.showOpeningStatus = false,
    this.addLabel = 'إضافة صنف آخر',
    this.quantityLabel = 'الكمية',
    this.firstQuantityFieldKey,
  });

  final List<EditableStockLine> lines;
  final List<ProductStockSummary> products;
  final VoidCallback onAddLine;
  final ValueChanged<int> onRemoveLine;
  final void Function(int index, ProductStockSummary product) onProductChanged;
  final bool showBalance;
  final bool showOpeningStatus;
  final String addLabel;
  final String quantityLabel;
  final Key? firstQuantityFieldKey;

  ProductStockSummary? _findProduct(int? productId) {
    if (productId == null) return null;
    for (final p in products) {
      if (p.productId == productId) return p;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < lines.length; i++) ...[
          _StockLineCard(
            index: i,
            line: lines[i],
            products: products,
            selectedProduct: _findProduct(lines[i].productId),
            canRemove: lines.length > 1,
            showBalance: showBalance,
            showOpeningStatus: showOpeningStatus,
            quantityLabel: quantityLabel,
            quantityFieldKey: i == 0 ? firstQuantityFieldKey : null,
            onProductChanged: (product) => onProductChanged(i, product),
            onRemove: () => onRemoveLine(i),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SecondaryButton(
            label: addLabel,
            icon: LucideIcons.plus,
            onPressed: onAddLine,
          ),
        ),
      ],
    );
  }
}

class _StockLineCard extends StatelessWidget {
  const _StockLineCard({
    required this.index,
    required this.line,
    required this.products,
    required this.selectedProduct,
    required this.canRemove,
    required this.showBalance,
    required this.showOpeningStatus,
    required this.quantityLabel,
    this.quantityFieldKey,
    required this.onProductChanged,
    required this.onRemove,
  });

  final int index;
  final EditableStockLine line;
  final List<ProductStockSummary> products;
  final ProductStockSummary? selectedProduct;
  final bool canRemove;
  final bool showBalance;
  final bool showOpeningStatus;
  final String quantityLabel;
  final Key? quantityFieldKey;
  final ValueChanged<ProductStockSummary> onProductChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('صنف #${index + 1}', style: AppTypography.titleSmall),
              const Spacer(),
              if (canRemove)
                IconButton(
                  tooltip: 'حذف الصنف',
                  onPressed: onRemove,
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: AppColors.error,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          StockProductPickerField(
            key: ValueKey<String>('line_product_${index}_${line.productId}'),
            products: products,
            selectedProductId: line.productId,
            showBalance: showBalance,
            showOpeningStatus: showOpeningStatus,
            errorText: line.productError,
            onSelected: onProductChanged,
          ),
          if (selectedProduct != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'الرصيد المتاح: ${selectedProduct!.currentBalance.toDisplayString()} ${selectedProduct!.unitName}',
              style: AppTypography.asTabular(AppTypography.bodySmall).copyWith(
                color: selectedProduct!.currentBalance.isPositive
                    ? AppColors.primary
                    : AppColors.warning,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          LabeledInputField(
            key: quantityFieldKey ?? ValueKey<String>('line_qty_$index'),
            controller: line.quantityController,
            label: quantityLabel,
            hintText: 'مثال: 5 أو 2.5',
            isRequired: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            unitLabel: selectedProduct?.unitName,
            validator: (value) {
              final parsed = ScaledQuantity.tryParseDecimal(value ?? '');
              if (parsed == null || !parsed.isPositive) {
                return 'أدخل كمية صحيحة أكبر من صفر.';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }
}
