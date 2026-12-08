import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../../domain/entities/warehouse.dart';
import '../../domain/repositories/warehouses_repository.dart';
import '../datasources/warehouses_dao.dart';

/// SQLite-backed implementation of [WarehousesRepository].
class WarehousesRepositoryImpl implements WarehousesRepository {
  const WarehousesRepositoryImpl({required this._dao});

  final WarehousesDao _dao;

  @override
  Future<List<Warehouse>> getWarehouses({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    final rows = await _dao.queryAll(isActive: isActive, tx: tx);
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Future<Warehouse?> getWarehouseById(int id, {TransactionContext? tx}) async {
    final row = await _dao.queryById(id, tx: tx);
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<Warehouse> createWarehouse({
    required String name,
    required DateTime createdAt,
    TransactionContext? tx,
  }) async {
    final tsIso = IsoDate.formatTimestamp(createdAt);
    final int id;
    try {
      id = await _dao.insert(
        name: name,
        isDefault: false,
        isActive: true,
        createdAtIso: tsIso,
        updatedAtIso: tsIso,
        tx: tx,
      );
    } on DatabaseException catch (error) {
      if (_isUniqueConstraint(error)) {
        throw DuplicateWarehouseFailure(warehouseName: name, cause: error);
      }
      rethrow;
    }

    final created = await _dao.queryById(id, tx: tx);
    if (created == null) {
      throw const UnexpectedFailure();
    }
    return _mapRow(created);
  }

  @override
  Future<Warehouse> renameWarehouse({
    required int id,
    required String name,
    required DateTime updatedAt,
    TransactionContext? tx,
  }) async {
    final tsIso = IsoDate.formatTimestamp(updatedAt);
    final int updated;
    try {
      updated = await _dao.updateName(
        id: id,
        name: name,
        updatedAtIso: tsIso,
        tx: tx,
      );
    } on DatabaseException catch (error) {
      if (_isUniqueConstraint(error)) {
        throw DuplicateWarehouseFailure(warehouseName: name, cause: error);
      }
      rethrow;
    }

    if (updated == 0) {
      throw const NotFoundFailure();
    }
    final row = await _dao.queryById(id, tx: tx);
    if (row == null) {
      throw const NotFoundFailure();
    }
    return _mapRow(row);
  }

  static Warehouse _mapRow(Map<String, Object?> row) {
    return Warehouse(
      id: row['id']! as int,
      name: row['name']! as String,
      isDefault: (row['is_default']! as int) == 1,
      isActive: (row['is_active']! as int) == 1,
      createdAt: IsoDate.parseTimestamp(row['created_at']! as String),
      updatedAt: IsoDate.parseTimestamp(row['updated_at']! as String),
    );
  }

  static bool _isUniqueConstraint(DatabaseException error) {
    return error.isUniqueConstraintError() ||
        error.toString().toLowerCase().contains('unique');
  }
}
