import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

import 'product_type.dart';

/// Product catalog entity (`products` table).
///
/// By domain rule (`docs/database_analysis.md` §1, `docs/ui_ux_specification.md`
/// §12), products contain zero purchase or cost price fields, and
/// [ProductType.consumable] products always have a `null` [sellingPrice].
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.productType,
    required this.unitId,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.unitName,
    this.sellingPrice,
    this.lowStockThreshold,
    this.parentProductId,
    this.parentProductName,
  });

  final int id;
  final String name;
  final ProductType productType;
  final int unitId;
  final String? unitName;
  final Money? sellingPrice;
  final ScaledQuantity? lowStockThreshold;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Parent (general) product whose stock this variant consumes, or `null`.
  final int? parentProductId;
  final String? parentProductName;

  /// `true` when this product is a sellable variant of a general product.
  bool get isVariant => parentProductId != null;

  /// Product ID whose stock ledger balance governs this product (`parentProductId`
  /// for variants, [id] for standalone/parent products).
  int get stockProductId => parentProductId ?? id;

  Product copyWith({
    int? id,
    String? name,
    ProductType? productType,
    int? unitId,
    String? unitName,
    bool clearUnitName = false,
    Money? sellingPrice,
    bool clearSellingPrice = false,
    ScaledQuantity? lowStockThreshold,
    bool clearLowStockThreshold = false,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? parentProductId,
    String? parentProductName,
    bool clearParentProduct = false,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      productType: productType ?? this.productType,
      unitId: unitId ?? this.unitId,
      unitName: clearUnitName ? null : (unitName ?? this.unitName),
      sellingPrice: clearSellingPrice
          ? null
          : (sellingPrice ?? this.sellingPrice),
      lowStockThreshold: clearLowStockThreshold
          ? null
          : (lowStockThreshold ?? this.lowStockThreshold),
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      parentProductId: clearParentProduct
          ? null
          : (parentProductId ?? this.parentProductId),
      parentProductName: clearParentProduct
          ? null
          : (parentProductName ?? this.parentProductName),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Product &&
            other.id == id &&
            other.name == name &&
            other.productType == productType &&
            other.unitId == unitId &&
            other.unitName == unitName &&
            other.sellingPrice == sellingPrice &&
            other.lowStockThreshold == lowStockThreshold &&
            other.isActive == isActive &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.parentProductId == parentProductId &&
            other.parentProductName == parentProductName);
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    productType,
    unitId,
    unitName,
    sellingPrice,
    lowStockThreshold,
    isActive,
    createdAt,
    updatedAt,
    parentProductId,
    parentProductName,
  );

  @override
  String toString() {
    return 'Product(id: $id, name: $name, productType: $productType, '
        'unitId: $unitId, unitName: $unitName, sellingPrice: $sellingPrice, '
        'lowStockThreshold: $lowStockThreshold, isActive: $isActive)';
  }
}
