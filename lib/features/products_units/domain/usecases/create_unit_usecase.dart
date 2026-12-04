import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/unit_of_measure.dart';
import '../repositories/units_repository.dart';

/// Creates a new measurement unit after trimming, collapsing whitespace, and
/// rejecting empty or duplicate/confusing unit names.
class CreateUnitUseCase {
  const CreateUnitUseCase(this._unitsRepository, this._clock);

  final UnitsRepository _unitsRepository;
  final Clock _clock;

  Future<UnitOfMeasure> call(String rawName, {TransactionContext? tx}) async {
    final cleanedName = UnitNameNormalizer.cleanDisplayName(rawName);
    if (cleanedName.isEmpty) {
      throw const ValidationFailure(
        message: 'أدخل اسم وحدة القياس.',
        code: 'empty_unit_name',
      );
    }

    final candidateKey = UnitNameNormalizer.comparisonKey(cleanedName);
    final existingUnits = await _unitsRepository.getAll(tx: tx);
    for (final existing in existingUnits) {
      if (UnitNameNormalizer.comparisonKey(existing.name) == candidateKey) {
        throw DuplicateUnitFailure(unitName: cleanedName);
      }
    }

    return _unitsRepository.create(
      name: cleanedName,
      createdAt: _clock.now(),
      tx: tx,
    );
  }
}
