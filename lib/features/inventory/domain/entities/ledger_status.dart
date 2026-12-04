/// Lifecycle state of posted ledger records (`stock_movements.status`).
enum LedgerStatus {
  draft('draft', 'مسودة'),
  posted('posted', 'معتمدة'),
  reversed('reversed', 'معكوسة');

  const LedgerStatus(this.dbValue, this.arabicLabel);

  /// Canonical SQLite `TEXT` representation.
  final String dbValue;

  /// User-facing Arabic status label.
  final String arabicLabel;

  /// Parses [value] from SQLite `status` columns.
  static LedgerStatus fromDbValue(String value) {
    final normalized = value.trim();
    for (final item in values) {
      if (item.dbValue == normalized) {
        return item;
      }
    }
    throw ArgumentError.value(
      value,
      'value',
      'Unsupported ledger status "$value".',
    );
  }
}
