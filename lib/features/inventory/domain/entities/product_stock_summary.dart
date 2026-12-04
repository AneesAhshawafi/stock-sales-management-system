import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

/// Derived current stock summary for a product (`InventoryScreen` & pickers).
class ProductStockSummary {
  const ProductStockSummary({
    required this.productId,
    required this.productName,
    required this.productType,
    required this.unitName,
    required this.currentBalance,
    required this.hasOpeningBalance,
    required this.isLowStock,
    required this.isActive,
    this.lowStockThreshold,
    this.unitId,
  });

  final int productId;
  final String productName;
  final ProductType productType;
  final String unitName;
  final ScaledQuantity currentBalance;
  final ScaledQuantity? lowStockThreshold;
  final bool hasOpeningBalance;
  final bool isLowStock;
  final bool isActive;
  final int? unitId;

  ProductStockSummary copyWith({
    int? productId,
    String? productName,
    ProductType? productType,
    String? unitName,
    ScaledQuantity? currentBalance,
    ScaledQuantity? lowStockThreshold,
    bool clearLowStockThreshold = false,
    bool? hasOpeningBalance,
    bool? isLowStock,
    bool? isActive,
    int? unitId,
  }) {
    return ProductStockSummary(
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      productType: productType ?? this.productType,
      unitName: unitName ?? this.unitName,
      currentBalance: currentBalance ?? this.currentBalance,
      lowStockThreshold: clearLowStockThreshold
          ? null
          : (lowStockThreshold ?? this.lowStockThreshold),
      hasOpeningBalance: hasOpeningBalance ?? this.hasOpeningBalance,
      isLowStock: isLowStock ?? this.isLowStock,
      isActive: isActive ?? this.isActive,
      unitId: unitId ?? this.unitId,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ProductStockSummary &&
            other.productId == productId &&
            other.productName == productName &&
            other.productType == productType &&
            other.unitName == unitName &&
            other.currentBalance == currentBalance &&
            other.lowStockThreshold == lowStockThreshold &&
            other.hasOpeningBalance == hasOpeningBalance &&
            other.isLowStock == isLowStock &&
            other.isActive == isActive &&
            other.unitId == unitId);
  }

  @override
  int get hashCode => Object.hash(
    productId,
    productName,
    productType,
    unitName,
    currentBalance,
    lowStockThreshold,
    hasOpeningBalance,
    isLowStock,
    isActive,
    unitId,
  );

  @override
  String toString() {
    return 'ProductStockSummary(productId: $productId, '
        'productName: $productName, productType: $productType, '
        'unitName: $unitName, currentBalance: $currentBalance, '
        'lowStockThreshold: $lowStockThreshold, '
        'hasOpeningBalance: $hasOpeningBalance, isLowStock: $isLowStock, '
        'isActive: $isActive)';
  }
}
