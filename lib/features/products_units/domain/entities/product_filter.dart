import 'product_type.dart';

/// Filter parameters for querying products.
class ProductFilter {
  const ProductFilter({this.searchQuery = '', this.productType, this.isActive});

  final String searchQuery;
  final ProductType? productType;

  /// `true` for active products only, `false` for disabled only, `null` for
  /// all products regardless of active status.
  final bool? isActive;

  ProductFilter copyWith({
    String? searchQuery,
    ProductType? productType,
    bool clearProductType = false,
    bool? isActive,
    bool clearIsActive = false,
  }) {
    return ProductFilter(
      searchQuery: searchQuery ?? this.searchQuery,
      productType: clearProductType ? null : (productType ?? this.productType),
      isActive: clearIsActive ? null : (isActive ?? this.isActive),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ProductFilter &&
            other.searchQuery == searchQuery &&
            other.productType == productType &&
            other.isActive == isActive);
  }

  @override
  int get hashCode => Object.hash(searchQuery, productType, isActive);
}
