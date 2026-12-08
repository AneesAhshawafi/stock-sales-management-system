/// Route path constants for the `inventory` feature.
abstract final class InventoryRoutes {
  static const String stock = '/stock';
  static const String stockOpening = '/stock/opening';
  static const String stockReceipt = '/stock/receipt';
  static const String stockIssue = '/stock/issue';
  static const String stockTransfer = '/stock/transfer';
  static const String stockLedger = '/stock/ledger';
  static const String stockMovementDetailsPattern = '/stock/movements/:id';

  static String stockMovementDetailsLocation(int movementId) =>
      '/stock/movements/$movementId';

  static String stockOpeningEditLocation(int movementId) =>
      '$stockOpening?editId=$movementId';

  static String stockReceiptEditLocation(int movementId) =>
      '$stockReceipt?editId=$movementId';

  static String stockIssueEditLocation(int movementId) =>
      '$stockIssue?editId=$movementId';

  static String stockTransferEditLocation(int movementId) =>
      '$stockTransfer?editId=$movementId';

  static const String stockOpeningName = 'stock-opening';
  static const String stockReceiptName = 'stock-receipt';
  static const String stockIssueName = 'stock-issue';
  static const String stockTransferName = 'stock-transfer';
  static const String stockLedgerName = 'stock-ledger';
  static const String stockMovementDetailsName = 'stock-movement-details';
}
