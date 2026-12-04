import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/unit_of_measure.dart';
import '../repositories/units_repository.dart';

/// Fetches measurement units, optionally filtered by active status.
class GetUnitsUseCase {
  const GetUnitsUseCase(this._unitsRepository);

  final UnitsRepository _unitsRepository;

  Future<List<UnitOfMeasure>> call({bool? isActive, TransactionContext? tx}) {
    return _unitsRepository.getAll(isActive: isActive, tx: tx);
  }
}
