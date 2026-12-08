import 'package:flutter/material.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';

import '../../domain/entities/warehouse.dart';

/// Label-above-field dropdown picker for selecting a [Warehouse].
class WarehousePickerField extends StatelessWidget {
  const WarehousePickerField({
    required this.warehouses,
    required this.selectedWarehouseId,
    required this.onChanged,
    super.key,
    this.label = 'المخزن',
    this.isRequired = true,
    this.enabled = true,
    this.errorText,
  });

  final List<Warehouse> warehouses;
  final int? selectedWarehouseId;
  final ValueChanged<int?> onChanged;
  final String label;
  final bool isRequired;
  final bool enabled;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final effectiveList = warehouses.isEmpty
        ? <Warehouse>[
            Warehouse(
              id: 1,
              name: 'المخزن الرئيسي',
              isDefault: true,
              isActive: true,
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          ]
        : warehouses;

    final resolvedValue = effectiveList.any((w) => w.id == selectedWarehouseId)
        ? selectedWarehouseId
        : effectiveList.first.id;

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
        DropdownButtonFormField<int>(
          key: ValueKey<String>(
            '$label-$resolvedValue-${effectiveList.length}',
          ),
          initialValue: resolvedValue,
          isExpanded: true,
          decoration: InputDecoration(errorText: errorText),
          items: effectiveList
              .map(
                (w) => DropdownMenuItem<int>(
                  value: w.id,
                  child: Text(
                    w.name,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLarge,
                  ),
                ),
              )
              .toList(growable: false),
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}
