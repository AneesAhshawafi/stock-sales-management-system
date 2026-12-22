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
    int? parentProductId,
    bool isActive = true,
    TransactionContext? tx,
  }) async {
    final cleanedName = UnitNameNormalizer.cleanDisplayName(name);
    if (cleanedName.isEmpty) {
      throw const EmptyProductNameFailure();
    }

    if (parentProductId == null && (unitId == null || unitId <= 0)) {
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

    // Variant rules (one level only): a variant is saleable, shares the unit
    // of its parent, and owns no stock of its own.
    Product? parent;
    if (parentProductId != null) {
      if (productType != ProductType.saleable) {
        throw const ValidationFailure(
          message: 'الصنف الفرعي يجب أن يكون بضاعة قابلة للبيع.',
          code: 'variant_must_be_saleable',
        );
      }
      if (existing != null && existing.id == parentProductId) {
        throw const ValidationFailure(
          message: 'لا يمكن ربط المنتج بنفسه.',
          code: 'variant_parent_self',
        );
      }
      parent = await _productsRepository.getById(parentProductId, tx: tx);
      if (parent == null) {
        throw const NotFoundFailure(message: 'المنتج الأب غير موجود.');
      }
      if (parent.isVariant || parent.productType != ProductType.saleable) {
        throw const ValidationFailure(
          message: 'المنتج الأب يجب أن يكون منتجاً عاماً قابلاً للبيع وليس صنفاً فرعياً.',
          code: 'invalid_variant_parent',
        );
      }
      if (!parent.isActive && existing?.parentProductId != parentProductId) {
        throw const InactiveEntityFailure();
      }
      if (existing != null) {
        if (await _productsRepository.hasVariants(existing.id, tx: tx)) {
          throw const ValidationFailure(
            message: 'لا يمكن تحويل منتج لديه أصناف فرعية إلى صنف فرعي.',
            code: 'product_with_variants_cannot_be_variant',
          );
        }
        if (existing.parentProductId != parentProductId &&
            await _productsRepository.isProductReferenced(
              existing.id,
              tx: tx,
            )) {
          throw const ValidationFailure(
            message: 'لا يمكن تحويل منتج له حركات سابقة إلى صنف فرعي.',
            code: 'referenced_product_cannot_be_variant',
          );
        }
      }
    } else if (existing != null &&
        await _productsRepository.hasVariants(existing.id, tx: tx)) {
      if (productType == ProductType.consumable) {
        throw const ValidationFailure(
          message: 'لا يمكن تحويل منتج لديه أصناف فرعية إلى مستلزم استهلاكي.',
          code: 'product_with_variants_cannot_be_consumable',
        );
      }
      if (unitId != existing.unitId) {
        throw const ValidationFailure(
          message: 'لا يمكن تغيير وحدة منتج لديه أصناف فرعية.',
          code: 'cannot_change_unit_with_variants',
        );
      }
    }

    final resolvedUnitId = parent?.unitId ?? unitId!;
    final unit = await _unitsRepository.getById(resolvedUnitId, tx: tx);
    if (unit == null) {
      throw const NotFoundFailure(message: 'وحدة القياس المحددة غير موجودة.');
    }

    if (!unit.isActive && existing?.unitId != resolvedUnitId) {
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

    if (parent == null &&
        lowStockThreshold != null &&
        lowStockThreshold.isNegative) {
      throw const InvalidQuantityFailure(
        message: AppErrorMessages.quantityMustBeNonNegative,
      );
    }
    final effectiveThreshold = parent == null ? lowStockThreshold : null;

    final now = _clock.now();
    if (existing == null) {
      return _productsRepository.create(
        name: cleanedName,
        productType: productType,
        unitId: resolvedUnitId,
        sellingPrice: effectiveSellingPrice,
        lowStockThreshold: effectiveThreshold,
        parentProductId: parentProductId,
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
      unitId: resolvedUnitId,
      sellingPrice: effectiveSellingPrice,
      lowStockThreshold: effectiveThreshold,
      parentProductId: parentProductId,
      isActive: isActive,
      updatedAt: now,
      tx: tx,
    );
  }
}
