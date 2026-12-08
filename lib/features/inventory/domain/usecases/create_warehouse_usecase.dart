import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/unit_of_measure.dart';

import '../entities/warehouse.dart';
import '../repositories/warehouses_repository.dart';

/// Validates and creates a new active warehouse, rejecting blank or normalized
/// duplicate Arabic/Latin names.
class CreateWarehouseUseCase {
  const CreateWarehouseUseCase(this._repository, this._clock);

  final WarehousesRepository _repository;
  final Clock _clock;

  Future<Warehouse> call(String rawName, {TransactionContext? tx}) async {
    final cleanedName = UnitNameNormalizer.cleanDisplayName(rawName);
    if (cleanedName.isEmpty) {
      throw const EmptyWarehouseNameFailure();
    }

    final targetKey = UnitNameNormalizer.comparisonKey(cleanedName);
    final existing = await _repository.getWarehouses(tx: tx);
    for (final warehouse in existing) {
      if (UnitNameNormalizer.comparisonKey(warehouse.name) == targetKey) {
        throw DuplicateWarehouseFailure(warehouseName: cleanedName);
      }
    }

    return _repository.createWarehouse(
      name: cleanedName,
      createdAt: _clock.now(),
      tx: tx,
    );
  }
}
