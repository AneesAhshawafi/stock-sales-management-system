import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

/// Input line item for recording or editing a multi-product stock movement.
class StockMovementLineInput {
  const StockMovementLineInput({
    required this.productId,
    required this.quantity,
  });

  final int productId;
  final ScaledQuantity quantity;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StockMovementLineInput &&
            other.productId == productId &&
            other.quantity == quantity);
  }

  @override
  int get hashCode => Object.hash(productId, quantity);

  @override
  String toString() =>
      'StockMovementLineInput(productId: $productId, quantity: $quantity)';
}
