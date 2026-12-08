import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/stock_ledger_entry.dart';
import '../entities/stock_movement_type.dart';
import '../repositories/inventory_repository.dart';

/// Fetches paginated stock ledger entries with creator info, attachments, and
/// reversal references.
class GetStockLedgerUseCase {
  const GetStockLedgerUseCase(this._repository);

  final InventoryRepository _repository;

  Future<List<StockLedgerEntry>> call({
    int? productId,
    int? warehouseId,
    StockMovementType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) {
    if (productId != null && productId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف المنتج غير صالح.',
        code: 'invalid_product_id',
      );
    }
    if (warehouseId != null && warehouseId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف المخزن غير صالح.',
        code: 'invalid_warehouse_id',
      );
    }
    if (limit <= 0) {
      throw const ValidationFailure(
        message: 'حد الصفوف يجب أن يكون أكبر من صفر.',
        code: 'invalid_limit',
      );
    }
    if (offset < 0) {
      throw const ValidationFailure(
        message: 'إزاحة الصفوف يجب أن تكون موجبة أو صفر.',
        code: 'invalid_offset',
      );
    }
    return _repository.getStockLedger(
      productId: productId,
      warehouseId: warehouseId,
      type: type,
      day: day,
      limit: limit,
      offset: offset,
      tx: tx,
    );
  }
}
