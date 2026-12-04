import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

/// Input line item submitted when creating and posting a sales invoice.
class SaleLineInput {
  const SaleLineInput({
    required this.productId,
    required this.quantity,
    required this.unitPrice,
  });

  final int productId;
  final ScaledQuantity quantity;
  final Money unitPrice;

  /// Computes the exact integer line total (`unitPrice * quantity`).
  Money get lineTotal => unitPrice.multiplyByScaledQuantity(quantity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SaleLineInput &&
            other.productId == productId &&
            other.quantity == quantity &&
            other.unitPrice == unitPrice);
  }

  @override
  int get hashCode => Object.hash(productId, quantity, unitPrice);

  @override
  String toString() =>
      'SaleLineInput(productId: $productId, quantity: $quantity, '
      'unitPrice: $unitPrice)';
}
