import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

/// Input line item passed by Sales when posting an invoice to deduct stock
/// atomically inside the invoice transaction.
class SaleStockDeductionLine {
  const SaleStockDeductionLine({
    required this.productId,
    required this.quantity,
    this.lineDescription,
  });

  final int productId;
  final ScaledQuantity quantity;
  final String? lineDescription;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SaleStockDeductionLine &&
            other.productId == productId &&
            other.quantity == quantity &&
            other.lineDescription == lineDescription);
  }

  @override
  int get hashCode => Object.hash(productId, quantity, lineDescription);

  @override
  String toString() =>
      'SaleStockDeductionLine(productId: $productId, quantity: $quantity, '
      'lineDescription: $lineDescription)';
}
