import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/warehouse.dart';
import '../repositories/warehouses_repository.dart';

/// Lists available storage warehouses ordered with the default warehouse first.
class GetWarehousesUseCase {
  const GetWarehousesUseCase(this._repository);

  final WarehousesRepository _repository;

  Future<List<Warehouse>> call({bool? isActive, TransactionContext? tx}) {
    return _repository.getWarehouses(isActive: isActive, tx: tx);
  }
}
