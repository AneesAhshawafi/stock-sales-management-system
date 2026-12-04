/// Product classification (`products.product_type`).
enum ProductType {
  /// Goods available for both stock movements and sales invoices.
  saleable,

  /// Internal consumable supplies tracked in stock only (never sold).
  consumable;

  /// Canonical SQLite storage value (`'saleable'` or `'consumable'`).
  String get dbValue => switch (this) {
    ProductType.saleable => 'saleable',
    ProductType.consumable => 'consumable',
  };

  /// Singular Arabic label used on product forms and badges.
  String get labelAr => switch (this) {
    ProductType.saleable => 'بضاعة قابلة للبيع',
    ProductType.consumable => 'مستلزم استهلاكي',
  };

  /// Plural Arabic label used in list filter chips.
  String get filterLabelAr => switch (this) {
    ProductType.saleable => 'بضاعة قابلة للبيع',
    ProductType.consumable => 'مستلزمات استهلاكية',
  };

  /// Parses a persisted database `product_type` string into [ProductType].
  static ProductType fromDbValue(String value) {
    return switch (value) {
      'saleable' => ProductType.saleable,
      'consumable' => ProductType.consumable,
      _ => throw ArgumentError.value(
        value,
        'value',
        'Unsupported product_type value.',
      ),
    };
  }
}
