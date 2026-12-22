import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../../domain/entities/product.dart';
import '../../domain/entities/product_filter.dart';
import '../../domain/entities/product_type.dart';
import '../../domain/repositories/products_repository.dart';
import '../datasources/products_dao.dart';

/// SQLite-backed implementation of [ProductsRepository].
class ProductsRepositoryImpl implements ProductsRepository {
  const ProductsRepositoryImpl(this._dao);

  final ProductsDao _dao;

  @override
  Future<List<Product>> getProducts(
    ProductFilter filter, {
    TransactionContext? tx,
  }) async {
    final rows = await _dao.queryProducts(
      searchQuery: filter.searchQuery,
      productTypeDbValue: filter.productType?.dbValue,
      isActive: filter.isActive,
      tx: tx,
    );
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Future<Product?> getById(int id, {TransactionContext? tx}) async {
    final row = await _dao.getRowById(id, tx: tx);
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<Product> create({
    required String name,
    required ProductType productType,
    required int unitId,
    required bool isActive,
    required DateTime createdAt,
    required DateTime updatedAt,
    Money? sellingPrice,
    ScaledQuantity? lowStockThreshold,
    int? parentProductId,
    TransactionContext? tx,
  }) async {
    final createdAtIso = IsoDate.formatTimestamp(createdAt);
    final updatedAtIso = IsoDate.formatTimestamp(updatedAt);
    try {
      final id = await _dao.insertRow(
        name: name,
        productTypeDbValue: productType.dbValue,
        unitId: unitId,
        sellingPriceMinor: sellingPrice?.minorAmount,
        lowStockThresholdScaled: lowStockThreshold?.scaledValue,
        isActive: isActive,
        createdAtIso: createdAtIso,
        updatedAtIso: updatedAtIso,
        parentProductId: parentProductId,
        tx: tx,
      );
      final inserted = await getById(id, tx: tx);
      if (inserted == null) {
        throw const NotFoundFailure();
      }
      return inserted;
    } on DatabaseException catch (e) {
      throw _translateDbException(e);
    }
  }

  @override
  Future<Product> update({
    required int id,
    required String name,
    required ProductType productType,
    required int unitId,
    required bool isActive,
    required DateTime updatedAt,
    Money? sellingPrice,
    ScaledQuantity? lowStockThreshold,
    int? parentProductId,
    TransactionContext? tx,
  }) async {
    final updatedAtIso = IsoDate.formatTimestamp(updatedAt);
    try {
      final updatedCount = await _dao.updateRow(
        id: id,
        name: name,
        productTypeDbValue: productType.dbValue,
        unitId: unitId,
        sellingPriceMinor: sellingPrice?.minorAmount,
        lowStockThresholdScaled: lowStockThreshold?.scaledValue,
        isActive: isActive,
        updatedAtIso: updatedAtIso,
        parentProductId: parentProductId,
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
    } on DatabaseException catch (e) {
      throw _translateDbException(e);
    }
  }

  @override
  Future<Product> setActive({
    required int id,
    required bool isActive,
    required DateTime updatedAt,
    TransactionContext? tx,
  }) async {
    final updatedCount = await _dao.updateActive(
      id: id,
      isActive: isActive,
      updatedAtIso: IsoDate.formatTimestamp(updatedAt),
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
  Future<bool> isProductReferenced(int id, {TransactionContext? tx}) {
    return _dao.isProductReferenced(id, tx: tx);
  }

  @override
  Future<bool> hasVariants(int id, {TransactionContext? tx}) {
    return _dao.hasVariants(id, tx: tx);
  }

  @override
  Future<bool> hasSaleLines(int id, {TransactionContext? tx}) {
    return _dao.hasSaleLines(id, tx: tx);
  }

  @override
  Future<void> deleteProduct(int id, {TransactionContext? tx}) async {
    if (await _dao.isProductReferenced(id, tx: tx)) {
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

  static Product _mapRow(Map<String, Object?> row) {
    final priceMinor = row['selling_price_minor'] as int?;
    final thresholdScaled = row['low_stock_threshold'] as int?;
    return Product(
      id: row['id']! as int,
      name: row['name']! as String,
      productType: ProductType.fromDbValue(row['product_type']! as String),
      unitId: row['unit_id']! as int,
      unitName: row['unit_name'] as String?,
      sellingPrice: priceMinor == null ? null : Money(priceMinor),
      lowStockThreshold: thresholdScaled == null
          ? null
          : ScaledQuantity(thresholdScaled),
      isActive: (row['is_active']! as int) == 1,
      createdAt: IsoDate.parseTimestamp(row['created_at']! as String),
      updatedAt: IsoDate.parseTimestamp(row['updated_at']! as String),
      parentProductId: row['parent_product_id'] as int?,
      parentProductName: row['parent_product_name'] as String?,
    );
  }

  static AppFailure _translateDbException(DatabaseException e) {
    final msg = e.toString();
    if (msg.contains('Cannot change sold product to consumable')) {
      return ValidationFailure(
        message: 'لا يمكن تحويل منتج مباع مسبقاً إلى مستلزم استهلاكي.',
        code: 'cannot_change_sold_product_to_consumable',
        cause: e,
      );
    }
    if (msg.contains('selling_price_minor')) {
      return InvalidPriceFailure(cause: e);
    }
    if (msg.contains('FOREIGN KEY constraint failed')) {
      return NotFoundFailure(
        message: 'وحدة القياس المحددة غير موجودة.',
        cause: e,
      );
    }
    return ValidationFailure(
      message: AppErrorMessages.transactionAborted,
      code: 'database_constraint',
      cause: e,
    );
  }
}
