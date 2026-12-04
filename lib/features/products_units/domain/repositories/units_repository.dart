import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/unit_of_measure.dart';

/// Pure-Dart repository contract for measurement units (`units` table).
abstract interface class UnitsRepository {
  /// Returns all units optionally filtered by [isActive].
  Future<List<UnitOfMeasure>> getAll({bool? isActive, TransactionContext? tx});

  /// Returns the unit with [id], or `null` if none exists.
  Future<UnitOfMeasure?> getById(int id, {TransactionContext? tx});

  /// Persists a newly created active unit with SQLite-generated ID.
  Future<UnitOfMeasure> create({
    required String name,
    required DateTime createdAt,
    TransactionContext? tx,
  });

  /// Updates the [isActive] status of the unit identified by [id].
  Future<UnitOfMeasure> setActive({
    required int id,
    required bool isActive,
    TransactionContext? tx,
  });

  /// Returns `true` when [id] is referenced by products, stock movements, or
  /// sale lines.
  Future<bool> isUnitReferenced(int id, {TransactionContext? tx});

  /// Deletes an unreferenced unit; throws `CannotDeleteReferencedRecordFailure`
  /// if referenced by existing products or ledger records.
  Future<void> deleteUnit(int id, {TransactionContext? tx});
}
