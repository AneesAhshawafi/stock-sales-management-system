import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/product.dart';
import '../entities/product_filter.dart';
import '../entities/product_type.dart';
import '../entities/unit_of_measure.dart';
import '../repositories/products_repository.dart';
import '../repositories/units_repository.dart';

/// Creates or updates a product while enforcing all catalog invariants:
/// - non-empty product name (`أدخل اسم المنتج.`)
/// - valid selected unit (`اختر وحدة القياس.`)
/// - `consumable` products always have `null` selling price
/// - optional `saleable` selling price must be `> 0` when supplied
/// - optional `lowStockThreshold` must be `>= 0` when supplied
/// - zero purchase or cost price fields
class SaveProductUseCase {
  const SaveProductUseCase(
    this._productsRepository,
    this._unitsRepository,
    this._clock,
  );

  final ProductsRepository _productsRepository;
  final UnitsRepository _unitsRepository;
  final Clock _clock;

  Future<Product> call({
    int? id,
    required String name,
    required ProductType productType,
    required int? unitId,
    Money? sellingPrice,
    ScaledQuantity? lowStockThreshold,
    bool isActive = true,
    TransactionContext? tx,
  }) async {
    final cleanedName = UnitNameNormalizer.cleanDisplayName(name);
    if (cleanedName.isEmpty) {
      throw const EmptyProductNameFailure();
    }

    if (unitId == null || unitId <= 0) {
      throw const UnitRequiredFailure();
    }

    final Product? existing;
    if (id != null) {
      existing = await _productsRepository.getById(id, tx: tx);
      if (existing == null) {
        throw const NotFoundFailure();
      }
    } else {
      existing = null;
    }

    final candidateKey = UnitNameNormalizer.comparisonKey(cleanedName);
    final allProducts = await _productsRepository.getProducts(
      const ProductFilter(),
      tx: tx,
    );
    for (final other in allProducts) {
      if (other.id != existing?.id &&
          UnitNameNormalizer.comparisonKey(other.name) == candidateKey) {
        throw DuplicateProductFailure(productName: cleanedName);
      }
    }

    final unit = await _unitsRepository.getById(unitId, tx: tx);
    if (unit == null) {
      throw const NotFoundFailure(message: 'وحدة القياس المحددة غير موجودة.');
    }

    if (!unit.isActive && existing?.unitId != unitId) {
      throw const InactiveEntityFailure();
    }

    if (existing != null &&
        existing.productType == ProductType.saleable &&
        productType == ProductType.consumable &&
        await _productsRepository.hasSaleLines(existing.id, tx: tx)) {
      throw const ValidationFailure(
        message: 'لا يمكن تحويل منتج مباع مسبقاً إلى مستلزم استهلاكي.',
        code: 'cannot_change_sold_product_to_consumable',
      );
    }

    final Money? effectiveSellingPrice;
    if (productType == ProductType.consumable) {
      effectiveSellingPrice = null;
    } else {
      if (sellingPrice != null && !sellingPrice.isPositive) {
        throw const InvalidPriceFailure();
      }
      effectiveSellingPrice = sellingPrice;
    }

    if (lowStockThreshold != null && lowStockThreshold.isNegative) {
      throw const InvalidQuantityFailure(
        message: AppErrorMessages.quantityMustBeNonNegative,
      );
    }

    final now = _clock.now();
    if (existing == null) {
      return _productsRepository.create(
        name: cleanedName,
        productType: productType,
        unitId: unitId,
        sellingPrice: effectiveSellingPrice,
        lowStockThreshold: lowStockThreshold,
        isActive: isActive,
        createdAt: now,
        updatedAt: now,
        tx: tx,
      );
    }

    return _productsRepository.update(
      id: existing.id,
      name: cleanedName,
      productType: productType,
      unitId: unitId,
      sellingPrice: effectiveSellingPrice,
      lowStockThreshold: lowStockThreshold,
      isActive: isActive,
      updatedAt: now,
      tx: tx,
    );
  }
}
