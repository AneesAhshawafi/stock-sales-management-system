/// Lifecycle status of a sales invoice in `sales.status`.
enum SaleStatus {
  draft('draft', 'مسودة'),
  posted('posted', 'معتمدة'),
  reversed('reversed', 'معكوسة');

  const SaleStatus(this.dbValue, this.arabicLabel);

  /// Canonical SQLite `TEXT` representation.
  final String dbValue;

  /// User-facing Arabic label.
  final String arabicLabel;

  /// Parses [value] from SQLite `sales.status`.
  static SaleStatus fromDbValue(String value) {
    final normalized = value.trim();
    for (final status in values) {
      if (status.dbValue == normalized) {
        return status;
      }
    }
    throw ArgumentError.value(value, 'value', 'Unknown sale status "$value".');
  }
}
