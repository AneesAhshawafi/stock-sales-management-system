import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';

import '../../domain/entities/unit_of_measure.dart';
import 'products_providers.dart';

/// Manages the full list of defined measurement units and mutations.
class UnitsListNotifier extends AsyncNotifier<List<UnitOfMeasure>> {
  @override
  Future<List<UnitOfMeasure>> build() async {
    ref.watch(catalogVersionProvider);
    final getUnits = await ref.watch(getUnitsUseCaseProvider.future);
    return getUnits();
  }

  /// Creates a new measurement unit and refreshes dependent unit lists.
  Future<UnitOfMeasure> createUnit(String rawName) async {
    final createUnit = await ref.read(createUnitUseCaseProvider.future);
    final created = await createUnit(rawName);
    ref.invalidateSelf();
    ref.invalidate(activeUnitsProvider);
    ref.read(catalogVersionProvider.notifier).bump();
    return created;
  }

  /// Toggles [unit]'s active status and refreshes unit lists.
  Future<UnitOfMeasure> toggleActive(UnitOfMeasure unit) async {
    final toggleUnit = await ref.read(toggleUnitActiveUseCaseProvider.future);
    final updated = await toggleUnit(unitId: unit.id);
    ref.invalidateSelf();
    ref.invalidate(activeUnitsProvider);
    ref.invalidate(productsListProvider);
    ref.read(catalogVersionProvider.notifier).bump();
    return updated;
  }
}

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides all defined measurement units (active and disabled).
final unitsListProvider =
    AsyncNotifierProvider<UnitsListNotifier, List<UnitOfMeasure>>(
      UnitsListNotifier.new,
      retry: _noRetry,
    );

/// Provides only active measurement units for product creation/editing forms.
final activeUnitsProvider = FutureProvider<List<UnitOfMeasure>>((ref) async {
  final getUnits = await ref.watch(getUnitsUseCaseProvider.future);
  return getUnits(isActive: true);
}, retry: _noRetry);
