/// Semantic document classification stored in `documents.document_type`.
enum DocumentType {
  receiptSlip('receipt_slip', 'سند توريد'),
  issuePermit('issue_permit', 'أمر تصريف'),
  bankDepositSlip('bank_deposit_slip', 'إيصال إيداع بنكي'),
  expenseReceipt('expense_receipt', 'سند مصروف'),
  saleDocument('sale_document', 'مستند فاتورة');

  const DocumentType(this.dbValue, this.arabicLabel);

  /// Canonical database `TEXT` representation.
  final String dbValue;

  /// User-facing Arabic label.
  final String arabicLabel;

  /// Parses [value] from SQLite `documents.document_type`.
  static DocumentType fromDbValue(String value) {
    final normalized = value.trim();
    for (final item in values) {
      if (item.dbValue == normalized) {
        return item;
      }
    }
    throw ArgumentError.value(
      value,
      'value',
      'Unknown document_type "$value".',
    );
  }
}
