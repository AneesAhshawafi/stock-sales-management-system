/// Lifecycle status stored in `cash_transactions.status`.
enum CashTransactionStatus {
  draft('draft', 'مسودة'),
  posted('posted', 'معتمدة'),
  reversed('reversed', 'معكوسة');

  const CashTransactionStatus(this.dbValue, this.arabicLabel);

  /// Canonical SQLite `TEXT` representation.
  final String dbValue;

  /// User-facing Arabic status label.
  final String arabicLabel;

  /// Parses [value] from SQLite `cash_transactions.status`.
  static CashTransactionStatus fromDbValue(String value) {
    final normalized = value.trim();
    for (final status in values) {
      if (status.dbValue == normalized) {
        return status;
      }
    }
    throw ArgumentError.value(value, 'value', 'Unknown cash status "$value".');
  }
}
