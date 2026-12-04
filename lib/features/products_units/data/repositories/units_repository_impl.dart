import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../../domain/entities/unit_of_measure.dart';
import '../../domain/repositories/units_repository.dart';
import '../datasources/units_dao.dart';

/// SQLite-backed implementation of [UnitsRepository].
class UnitsRepositoryImpl implements UnitsRepository {
  const UnitsRepositoryImpl(this._dao);

  final UnitsDao _dao;

  @override
  Future<List<UnitOfMeasure>> getAll({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    final rows = await _dao.getAllRows(isActive: isActive, tx: tx);
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Future<UnitOfMeasure?> getById(int id, {TransactionContext? tx}) async {
    final row = await _dao.getRowById(id, tx: tx);
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<UnitOfMeasure> create({
    required String name,
    required DateTime createdAt,
    TransactionContext? tx,
  }) async {
    final createdAtIso = IsoDate.formatTimestamp(createdAt);
    try {
      final id = await _dao.insertRow(
        name: name,
        isActive: true,
        createdAtIso: createdAtIso,
        tx: tx,
      );
      final inserted = await getById(id, tx: tx);
      if (inserted != null) {
        return inserted;
      }
      return UnitOfMeasure(
        id: id,
        name: name,
        isActive: true,
        createdAt: IsoDate.parseTimestamp(createdAtIso),
      );
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw DuplicateUnitFailure(unitName: name, cause: e);
      }
      rethrow;
    }
  }

  @override
  Future<UnitOfMeasure> setActive({
    required int id,
    required bool isActive,
    TransactionContext? tx,
  }) async {
    final updatedCount = await _dao.updateActive(
      id: id,
      isActive: isActive,
      tx: tx,
    );
    if (updatedCount == 0) {
      throw const NotFoundFailure();
    }
    final updated = await getById(id, tx: tx);
    if (updated == null) {
      throw const NotFoundFailure();
    }
    return updated;
  }

  @override
  Future<bool> isUnitReferenced(int id, {TransactionContext? tx}) {
    return _dao.isUnitReferenced(id, tx: tx);
  }

  @override
  Future<void> deleteUnit(int id, {TransactionContext? tx}) async {
    if (await _dao.isUnitReferenced(id, tx: tx)) {
      throw const CannotDeleteReferencedRecordFailure();
    }
    try {
      final deleted = await _dao.deleteRow(id, tx: tx);
      if (deleted == 0) {
        throw const NotFoundFailure();
      }
    } on DatabaseException catch (e) {
      throw CannotDeleteReferencedRecordFailure(cause: e);
    }
  }

  static UnitOfMeasure _mapRow(Map<String, Object?> row) {
    return UnitOfMeasure(
      id: row['id']! as int,
      name: row['name']! as String,
      isActive: (row['is_active']! as int) == 1,
      createdAt: IsoDate.parseTimestamp(row['created_at']! as String),
    );
  }
}
