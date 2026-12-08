import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/unit_of_measure.dart';

import '../entities/warehouse.dart';
import '../repositories/warehouses_repository.dart';

/// Validates and renames an existing warehouse (including the default
/// warehouse), rejecting blank or duplicate normalized names.
class RenameWarehouseUseCase {
  const RenameWarehouseUseCase(this._repository, this._clock);

  final WarehousesRepository _repository;
  final Clock _clock;

  Future<Warehouse> call({
    required int warehouseId,
    required String rawName,
    TransactionContext? tx,
  }) async {
    if (warehouseId <= 0) {
      throw const NotFoundFailure();
    }

    final cleanedName = UnitNameNormalizer.cleanDisplayName(rawName);
    if (cleanedName.isEmpty) {
      throw const EmptyWarehouseNameFailure();
    }

    final target = await _repository.getWarehouseById(warehouseId, tx: tx);
    if (target == null) {
      throw const NotFoundFailure();
    }

    final targetKey = UnitNameNormalizer.comparisonKey(cleanedName);
    final existing = await _repository.getWarehouses(tx: tx);
    for (final warehouse in existing) {
      if (warehouse.id != warehouseId &&
          UnitNameNormalizer.comparisonKey(warehouse.name) == targetKey) {
        throw DuplicateWarehouseFailure(warehouseName: cleanedName);
      }
    }

    return _repository.renameWarehouse(
      id: warehouseId,
      name: cleanedName,
      updatedAt: _clock.now(),
      tx: tx,
    );
  }
}
