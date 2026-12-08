import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/stock_ledger_entry.dart';
import '../repositories/inventory_repository.dart';

/// Fetches full details (lines, warehouses, attachments, lineage) for a single
/// stock movement.
class GetStockMovementDetailsUseCase {
  const GetStockMovementDetailsUseCase(this._repository);

  final InventoryRepository _repository;

  Future<StockLedgerEntry?> call(int movementId, {TransactionContext? tx}) {
    if (movementId <= 0) {
      throw const NotFoundFailure();
    }
    return _repository.getMovementDetails(movementId, tx: tx);
  }
}
