/// Cash flow direction stored in `cash_transactions.direction`.
enum CashDirection {
  inDirection('in', 'مبلغ داخل'),
  outDirection('out', 'مبلغ خارج');

  const CashDirection(this.dbValue, this.arabicLabel);

  /// Canonical SQLite `TEXT` representation (`'in'` or `'out'`).
  final String dbValue;

  /// User-facing Arabic direction label (`مبلغ داخل` / `مبلغ خارج`).
  final String arabicLabel;

  /// Opposite cash flow direction used when recording compensating reversals.
  CashDirection get flipped => this == inDirection ? outDirection : inDirection;

  /// Parses [value] from SQLite `cash_transactions.direction`.
  static CashDirection fromDbValue(String value) {
    final normalized = value.trim();
    for (final direction in values) {
      if (direction.dbValue == normalized) {
        return direction;
      }
    }
    throw ArgumentError.value(
      value,
      'value',
      'Unknown cash direction "$value".',
    );
  }
}
