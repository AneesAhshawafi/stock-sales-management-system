import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';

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
    this.attachmentRelativePath,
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
  final String? attachmentRelativePath;

  bool get hasAttachment =>
      attachmentRelativePath != null &&
      attachmentRelativePath!.trim().isNotEmpty;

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
          other.attachmentRelativePath == attachmentRelativePath;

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
    attachmentRelativePath,
  );
}

/// Daily Inventory Movement Report (`تقرير حركة المخزون اليومي`) for a single
/// local date (`YYYY-MM-DD`).
class DailyInventoryReport {
  const DailyInventoryReport({required this.date, required this.entries});

  /// Local calendar date formatted as `YYYY-MM-DD`.
  final String date;

  /// Ordered entries for [date].
  final List<DailyInventoryEntry> entries;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyInventoryReport &&
          other.date == date &&
          _listEquals(other.entries, entries);

  @override
  int get hashCode => Object.hash(date, Object.hashAll(entries));
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
