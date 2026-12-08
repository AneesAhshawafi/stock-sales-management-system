import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';

import '../../domain/entities/stock_movement_line_input.dart';
import '../widgets/stock_movement_lines_editor.dart';

/// Shared UI helpers for stock movement creation/edit forms.
abstract final class StockMovementFormHelper {
  /// Returns the initial operation timestamp using [centralWorkingDateProvider].
  static DateTime initialOperationDate(WidgetRef ref) {
    return ref.read(centralWorkingDateProvider.notifier).effectiveDateTime();
  }

  /// Opens an Arabic date picker and combines the chosen local date with the
  /// current wall-clock time from [clockProvider].
  static Future<DateTime?> pickDate({
    required BuildContext context,
    required WidgetRef ref,
    required DateTime current,
  }) async {
    final now = ref.read(clockProvider).now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current.toLocal(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null) return null;
    return IsoDate.combineLocalDateWithTime(picked, now);
  }

  /// Validates [editableLines], populates `productError` on any invalid row,
  /// and returns either parsed [StockMovementLineInput] lines or a top-level
  /// Arabic error string.
  static ({List<StockMovementLineInput>? lines, String? error})
  validateAndExtractLines(List<EditableStockLine> editableLines) {
    if (editableLines.isEmpty) {
      return (lines: null, error: 'أضف منتجاً واحداً على الأقل.');
    }

    final seenProductIds = <int>{};
    final parsed = <StockMovementLineInput>[];
    var hasProductError = false;
    var hasDuplicate = false;

    for (final row in editableLines) {
      row.productError = null;
      final pid = row.productId;
      if (pid == null || pid <= 0) {
        row.productError = 'اختر المنتج.';
        hasProductError = true;
        continue;
      }
      if (!seenProductIds.add(pid)) {
        row.productError = 'المنتج مكرر في سطر آخر.';
        hasDuplicate = true;
        continue;
      }
      final qty = ScaledQuantity.tryParseDecimal(row.quantityController.text);
      if (qty == null || !qty.isPositive) {
        continue;
      }
      parsed.add(StockMovementLineInput(productId: pid, quantity: qty));
    }

    if (hasDuplicate) {
      return (lines: null, error: 'لا يمكن تكرار نفس المنتج في أكثر من سطر.');
    }
    if (hasProductError) {
      return (lines: null, error: 'تحقق من اختيار المنتج في جميع الأسطر.');
    }
    if (parsed.length != editableLines.length) {
      return (lines: null, error: 'أدخل كمية صحيحة أكبر من صفر.');
    }
    return (lines: parsed, error: null);
  }
}
