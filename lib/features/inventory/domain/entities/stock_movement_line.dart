import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

/// Individual product quantity line belonging to a stock movement (`stock_movement_lines`).
class StockMovementLine {
  const StockMovementLine({
    required this.id,
    required this.movementId,
    required this.productId,
    required this.quantity,
    this.lineDescription,
    this.productName,
    this.unitName,
  });

  final int id;
  final int movementId;
  final int productId;
  final ScaledQuantity quantity;
  final String? lineDescription;
  final String? productName;
  final String? unitName;

  StockMovementLine copyWith({
    int? id,
    int? movementId,
    int? productId,
    ScaledQuantity? quantity,
    String? lineDescription,
    bool clearLineDescription = false,
    String? productName,
    bool clearProductName = false,
    String? unitName,
    bool clearUnitName = false,
  }) {
    return StockMovementLine(
      id: id ?? this.id,
      movementId: movementId ?? this.movementId,
      productId: productId ?? this.productId,
      quantity: quantity ?? this.quantity,
      lineDescription: clearLineDescription
          ? null
          : (lineDescription ?? this.lineDescription),
      productName: clearProductName ? null : (productName ?? this.productName),
      unitName: clearUnitName ? null : (unitName ?? this.unitName),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StockMovementLine &&
            other.id == id &&
            other.movementId == movementId &&
            other.productId == productId &&
            other.quantity == quantity &&
            other.lineDescription == lineDescription &&
            other.productName == productName &&
            other.unitName == unitName);
  }

  @override
  int get hashCode => Object.hash(
    id,
    movementId,
    productId,
    quantity,
    lineDescription,
    productName,
    unitName,
  );

  @override
  String toString() {
    return 'StockMovementLine(id: $id, movementId: $movementId, '
        'productId: $productId, quantity: $quantity, '
        'lineDescription: $lineDescription, productName: $productName, '
        'unitName: $unitName)';
  }
}
