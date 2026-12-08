import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/warehouse.dart';

/// Persistence contract for storage warehouses (`warehouses` table).
abstract interface class WarehousesRepository {
  /// Returns warehouses ordered with default warehouse first, then by `id ASC`.
  Future<List<Warehouse>> getWarehouses({
    bool? isActive,
    TransactionContext? tx,
  });

  /// Returns a warehouse by [id], or `null` if not found.
  Future<Warehouse?> getWarehouseById(int id, {TransactionContext? tx});

  /// Creates a new active warehouse with normalized [name].
  Future<Warehouse> createWarehouse({
    required String name,
    required DateTime createdAt,
    TransactionContext? tx,
  });

  /// Renames an existing warehouse [id] to [name] (including the default
  /// warehouse).
  Future<Warehouse> renameWarehouse({
    required int id,
    required String name,
    required DateTime updatedAt,
    TransactionContext? tx,
  });
}
