import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/unit_of_measure.dart';
import '../repositories/units_repository.dart';

/// Enables or disables a measurement unit without hard-deleting it so
/// historical product and ledger references remain intact.
class ToggleUnitActiveUseCase {
  const ToggleUnitActiveUseCase(this._unitsRepository);

  final UnitsRepository _unitsRepository;

  Future<UnitOfMeasure> call({
    required int unitId,
    bool? isActive,
    TransactionContext? tx,
  }) async {
    final existing = await _unitsRepository.getById(unitId, tx: tx);
    if (existing == null) {
      throw const NotFoundFailure();
    }

    final targetState = isActive ?? !existing.isActive;
    if (existing.isActive == targetState) {
      return existing;
    }

    return _unitsRepository.setActive(
      id: unitId,
      isActive: targetState,
      tx: tx,
    );
  }
}
