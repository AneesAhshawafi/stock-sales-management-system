import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../repositories/inventory_repository.dart';

/// Returns `true` when `app_settings.require_receipt_document` is `'true'`.
class IsReceiptDocumentRequiredUseCase {
  const IsReceiptDocumentRequiredUseCase(this._repository);

  final InventoryRepository _repository;

  Future<bool> call({TransactionContext? tx}) {
    return _repository.isReceiptDocumentRequired(tx: tx);
  }
}
