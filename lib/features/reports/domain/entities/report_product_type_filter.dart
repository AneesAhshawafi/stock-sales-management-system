/// Controls which active main product categories are included in report
/// queries and ending stock balance statistics.
enum ReportProductTypeFilter {
  /// Includes all active main products (both saleable and consumable).
  all,

  /// Includes active main saleable products only.
  saleableOnly,

  /// Includes active main consumable products only.
  consumableOnly;

  String get arabicLabel => switch (this) {
    ReportProductTypeFilter.all => 'الكل',
    ReportProductTypeFilter.saleableOnly => 'كل المنتجات القابلة للبيع',
    ReportProductTypeFilter.consumableOnly => 'كل المنتجات الاستهلاكية',
  };

  /// Matches `products.product_type` column when restricted to one category,
  /// or `null` when [all] is active.
  String? get dbProductType => switch (this) {
    ReportProductTypeFilter.all => null,
    ReportProductTypeFilter.saleableOnly => 'saleable',
    ReportProductTypeFilter.consumableOnly => 'consumable',
  };
}
