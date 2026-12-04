import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

/// Persisted line item of a sales invoice (`sale_lines` table).
///
/// Stores the historical [unitPrice] and [lineTotal] snapshots at the time of
/// sale so later catalog price changes never alter existing invoices.
class SaleLine {
  const SaleLine({
    required this.id,
    required this.saleId,
    required this.productId,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.productName,
    this.unitName,
  });

  final int id;
  final int saleId;
  final int productId;
  final ScaledQuantity quantity;
  final Money unitPrice;
  final Money lineTotal;
  final String? productName;
  final String? unitName;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SaleLine &&
            other.id == id &&
            other.saleId == saleId &&
            other.productId == productId &&
            other.quantity == quantity &&
            other.unitPrice == unitPrice &&
            other.lineTotal == lineTotal &&
            other.productName == productName &&
            other.unitName == unitName);
  }

  @override
  int get hashCode => Object.hash(
    id,
    saleId,
    productId,
    quantity,
    unitPrice,
    lineTotal,
    productName,
    unitName,
  );

  @override
  String toString() =>
      'SaleLine(id: $id, saleId: $saleId, productId: $productId, '
      'quantity: $quantity, unitPrice: $unitPrice, lineTotal: $lineTotal)';
}
