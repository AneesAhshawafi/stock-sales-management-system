import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';

import 'report_product_balance.dart';
import 'report_product_type_filter.dart';

/// A single row in [DailyInventoryReport].
///
/// Non-sale movements (`opening`, `receipt`, `issue`, `correction`) remain
/// individual movement lines, while `sale` movements are aggregated per
/// `(productId, createdByUserId)` with description `مبيعات (${userDisplayName})`.
class DailyInventoryEntry {
  const DailyInventoryEntry({
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.movementType,
    required this.direction,
    required this.quantity,
    required this.description,
    required this.sourceLabel,
    required this.operatorName,
    this.movementId,
    this.occurredAt,
    this.warehouseName,
    this.attachmentRelativePath,
    this.attachmentRelativePaths = const <String>[],
  });

  final int? movementId;
  final DateTime? occurredAt;
  final int productId;
  final String productName;
  final String unitName;
  final StockMovementType movementType;
  final MovementDirection direction;
  final ScaledQuantity quantity;
  final String description;
  final String sourceLabel;
  final String operatorName;
  final String? warehouseName;
  final String? attachmentRelativePath;
  final List<String> attachmentRelativePaths;

  List<String> get effectiveAttachmentPaths {
    final cleaned = attachmentRelativePaths
        .where((path) => path.trim().isNotEmpty)
        .toList(growable: false);
    if (cleaned.isNotEmpty) {
      return cleaned;
    }
    final single = attachmentRelativePath?.trim();
    if (single != null && single.isNotEmpty) {
      return <String>[single];
    }
    return const <String>[];
  }

  bool get hasAttachment => effectiveAttachmentPaths.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyInventoryEntry &&
          other.movementId == movementId &&
          other.occurredAt == occurredAt &&
          other.productId == productId &&
          other.productName == productName &&
          other.unitName == unitName &&
          other.movementType == movementType &&
          other.direction == direction &&
          other.quantity == quantity &&
          other.description == description &&
          other.sourceLabel == sourceLabel &&
          other.operatorName == operatorName &&
          other.warehouseName == warehouseName &&
          other.attachmentRelativePath == attachmentRelativePath &&
          _listEquals(other.attachmentRelativePaths, attachmentRelativePaths);

  @override
  int get hashCode => Object.hash(
    movementId,
    occurredAt,
    productId,
    productName,
    unitName,
    movementType,
    direction,
    quantity,
    description,
    sourceLabel,
    operatorName,
    warehouseName,
    attachmentRelativePath,
    Object.hashAll(attachmentRelativePaths),
  );
}

/// Inventory Movement Report (`تقرير حركة المخزون اليومي` / period report)
/// supporting date ranges, warehouse scoping, product filters, and ending
/// product balances.
class DailyInventoryReport {
  const DailyInventoryReport({
    required this.date,
    required this.entries,
    this.toDate,
    this.warehouseName,
    this.filteredProductIds = const <int>{},
    this.productTypeFilter = ReportProductTypeFilter.all,
    this.endingProductBalances = const <ReportProductBalance>[],
  });

  /// Start local calendar date formatted as `YYYY-MM-DD`.
  final String date;

  /// Optional inclusive end date (`YYYY-MM-DD`).
  final String? toDate;

  /// Optional scoped warehouse name (or null for all warehouses).
  final String? warehouseName;

  /// Selected product IDs when filtered.
  final Set<int> filteredProductIds;

  /// Selected product category scope (all / saleable only / consumable only).
  final ReportProductTypeFilter productTypeFilter;

  /// Remaining stock balances as of [effectiveEndDate].
  final List<ReportProductBalance> endingProductBalances;

  /// Ordered entries for the report period.
  final List<DailyInventoryEntry> entries;

  String get effectiveEndDate => toDate ?? date;

  bool get isSingleDay => toDate == null || toDate == date;

  bool get isProductFiltered => filteredProductIds.isNotEmpty;

  String get periodLabel =>
      isSingleDay ? date : 'من $date إلى $effectiveEndDate';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyInventoryReport &&
          other.date == date &&
          other.toDate == toDate &&
          other.warehouseName == warehouseName &&
          _setEquals(other.filteredProductIds, filteredProductIds) &&
          other.productTypeFilter == productTypeFilter &&
          _listEquals(other.endingProductBalances, endingProductBalances) &&
          _listEquals(other.entries, entries);

  @override
  int get hashCode => Object.hash(
    date,
    toDate,
    warehouseName,
    Object.hashAll(filteredProductIds),
    productTypeFilter,
    Object.hashAll(endingProductBalances),
    Object.hashAll(entries),
  );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _setEquals<T>(Set<T> a, Set<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  return a.containsAll(b);
}
