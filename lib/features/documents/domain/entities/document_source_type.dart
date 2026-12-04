/// Ledger entity type to which a [DocumentAttachment] is linked.
enum DocumentSourceType {
  /// Linked to `stock_movements(id)` via `documents.stock_movement_id`.
  stockMovement('stock_movement_id'),

  /// Linked to `cash_transactions(id)` via `documents.cash_transaction_id`.
  cashTransaction('cash_transaction_id'),

  /// Linked to `sales(id)` via `documents.sale_id`.
  sale('sale_id');

  const DocumentSourceType(this.columnName);

  /// Column name in the `documents` SQLite table.
  final String columnName;
}
