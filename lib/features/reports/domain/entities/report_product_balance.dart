import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

/// Remaining stock snapshot for a single product as of the end of a report
/// period (`toDate`).
class ReportProductBalance {
  const ReportProductBalance({
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.remainingBalance,
    this.warehouseId,
    this.warehouseName,
  });

  final int productId;
  final String productName;
  final String unitName;
  final ScaledQuantity remainingBalance;
  final int? warehouseId;
  final String? warehouseName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportProductBalance &&
          other.productId == productId &&
          other.productName == productName &&
          other.unitName == unitName &&
          other.remainingBalance == remainingBalance &&
          other.warehouseId == warehouseId &&
          other.warehouseName == warehouseName;

  @override
  int get hashCode => Object.hash(
    productId,
    productName,
    unitName,
    remainingBalance,
    warehouseId,
    warehouseName,
  );
}
