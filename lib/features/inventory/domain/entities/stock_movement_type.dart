/// Canonical stock movement classifications (`stock_movements.movement_type`).
enum StockMovementType {
  opening('opening', 'رصيد افتتاحي'),
  receipt('receipt', 'توريد'),
  issue('issue', 'تصريف'),
  sale('sale', 'مبيعات'),
  transfer('transfer', 'تحويل مخزني'),
  correction('correction', 'تصحيح');

  const StockMovementType(this.dbValue, this.arabicLabel);

  /// Canonical SQLite `TEXT` representation.
  final String dbValue;

  /// User-facing Arabic label.
  final String arabicLabel;

  /// Parses [value] from SQLite `stock_movements.movement_type`.
  static StockMovementType fromDbValue(String value) {
    final normalized = value.trim();
    for (final item in values) {
      if (item.dbValue == normalized) {
        return item;
      }
    }
    throw ArgumentError.value(
      value,
      'value',
      'Unsupported movement_type "$value".',
    );
  }
}
