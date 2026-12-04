/// Semantic transaction category stored in `cash_transactions.transaction_type`.
enum CashTransactionType {
  opening('opening', 'رصيد افتتاحي'),
  sale('sale', 'مبيعات'),
  expense('expense', 'مصروف'),
  bankDeposit('bank_deposit', 'إيداع بنكي'),
  correction('correction', 'تصحيح');

  const CashTransactionType(this.dbValue, this.arabicLabel);

  /// Canonical SQLite `TEXT` representation.
  final String dbValue;

  /// User-facing Arabic label.
  final String arabicLabel;

  /// Parses [value] from SQLite `cash_transactions.transaction_type`.
  static CashTransactionType fromDbValue(String value) {
    final normalized = value.trim();
    for (final type in values) {
      if (type.dbValue == normalized) {
        return type;
      }
    }
    throw ArgumentError.value(
      value,
      'value',
      'Unknown cash transaction_type "$value".',
    );
  }
}
