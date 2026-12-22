import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_filter.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/unit_of_measure.dart';
import 'package:stock_sales_management_system/features/products_units/domain/repositories/products_repository.dart';
import 'package:stock_sales_management_system/features/products_units/domain/repositories/units_repository.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/create_unit_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_product_by_id_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_products_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_units_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/save_product_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/toggle_product_active_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/toggle_unit_active_usecase.dart';

class _FakeClock implements Clock {
  _FakeClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;
}

class _InMemoryUnitsRepository implements UnitsRepository {
  final List<UnitOfMeasure> _units = <UnitOfMeasure>[];
  final Set<int> referencedUnitIds = <int>{};
  int _nextId = 1;

  @override
  Future<List<UnitOfMeasure>> getAll({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    return _units
        .where((u) => isActive == null || u.isActive == isActive)
        .toList(growable: false);
  }

  @override
  Future<UnitOfMeasure?> getById(int id, {TransactionContext? tx}) async {
    for (final unit in _units) {
      if (unit.id == id) return unit;
    }
    return null;
  }

  @override
  Future<UnitOfMeasure> create({
    required String name,
    required DateTime createdAt,
    TransactionContext? tx,
  }) async {
    final unit = UnitOfMeasure(
      id: _nextId++,
      name: name,
      isActive: true,
      createdAt: createdAt,
    );
    _units.add(unit);
    return unit;
  }

  @override
  Future<UnitOfMeasure> setActive({
    required int id,
    required bool isActive,
    TransactionContext? tx,
  }) async {
    final index = _units.indexWhere((u) => u.id == id);
    if (index == -1) throw const NotFoundFailure();
    final updated = _units[index].copyWith(isActive: isActive);
    _units[index] = updated;
    return updated;
  }

  @override
  Future<bool> isUnitReferenced(int id, {TransactionContext? tx}) async =>
      referencedUnitIds.contains(id);

  @override
  Future<void> deleteUnit(int id, {TransactionContext? tx}) async {
    if (referencedUnitIds.contains(id)) {
      throw const CannotDeleteReferencedRecordFailure();
    }
    final before = _units.length;
    _units.removeWhere((u) => u.id == id);
    if (_units.length == before) {
      throw const NotFoundFailure();
    }
  }
}

class _InMemoryProductsRepository implements ProductsRepository {
  _InMemoryProductsRepository(this._unitsRepository);

  final _InMemoryUnitsRepository _unitsRepository;
  final List<Product> _products = <Product>[];
  final Set<int> referencedProductIds = <int>{};
  final Set<int> soldProductIds = <int>{};
  int _nextId = 1;

  @override
  Future<List<Product>> getProducts(
    ProductFilter filter, {
    TransactionContext? tx,
  }) async {
    final query = filter.searchQuery.trim().toLowerCase();
    return _products
        .where((p) {
          if (filter.isActive != null && p.isActive != filter.isActive) {
            return false;
          }
          if (filter.productType != null &&
              p.productType != filter.productType) {
            return false;
          }
          if (query.isNotEmpty && !p.name.toLowerCase().contains(query)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<Product?> getById(int id, {TransactionContext? tx}) async {
    for (final product in _products) {
      if (product.id == id) return product;
    }
    return null;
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
    final unit = await _unitsRepository.getById(unitId, tx: tx);
    final parent = parentProductId == null
        ? null
        : await getById(parentProductId, tx: tx);
    final product = Product(
      id: _nextId++,
      name: name,
      productType: productType,
      unitId: unitId,
      unitName: unit?.name,
      sellingPrice: sellingPrice,
      lowStockThreshold: lowStockThreshold,
      parentProductId: parentProductId,
      parentProductName: parent?.name,
      isActive: isActive,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
    _products.add(product);
    return product;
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
    final index = _products.indexWhere((p) => p.id == id);
    if (index == -1) throw const NotFoundFailure();
    final unit = await _unitsRepository.getById(unitId, tx: tx);
    final parent = parentProductId == null
        ? null
        : await getById(parentProductId, tx: tx);
    final updated = _products[index].copyWith(
      name: name,
      productType: productType,
      unitId: unitId,
      unitName: unit?.name,
      sellingPrice: sellingPrice,
      clearSellingPrice: sellingPrice == null,
      lowStockThreshold: lowStockThreshold,
      clearLowStockThreshold: lowStockThreshold == null,
      parentProductId: parentProductId,
      parentProductName: parent?.name,
      clearParentProduct: parentProductId == null,
      isActive: isActive,
      updatedAt: updatedAt,
    );
    _products[index] = updated;
    return updated;
  }

  @override
  Future<Product> setActive({
    required int id,
    required bool isActive,
    required DateTime updatedAt,
    TransactionContext? tx,
  }) async {
    final index = _products.indexWhere((p) => p.id == id);
    if (index == -1) throw const NotFoundFailure();
    final updated = _products[index].copyWith(
      isActive: isActive,
      updatedAt: updatedAt,
    );
    _products[index] = updated;
    return updated;
  }

  @override
  Future<bool> isProductReferenced(int id, {TransactionContext? tx}) async =>
      referencedProductIds.contains(id);

  @override
  Future<bool> hasVariants(int id, {TransactionContext? tx}) async =>
      _products.any((p) => p.parentProductId == id);

  @override
  Future<bool> hasSaleLines(int id, {TransactionContext? tx}) async =>
      soldProductIds.contains(id);

  @override
  Future<void> deleteProduct(int id, {TransactionContext? tx}) async {
    if (referencedProductIds.contains(id)) {
      throw const CannotDeleteReferencedRecordFailure();
    }
    final before = _products.length;
    _products.removeWhere((p) => p.id == id);
    if (_products.length == before) {
      throw const NotFoundFailure();
    }
  }
}

void main() {
  late _FakeClock clock;
  late _InMemoryUnitsRepository unitsRepo;
  late _InMemoryProductsRepository productsRepo;

  late GetUnitsUseCase getUnits;
  late CreateUnitUseCase createUnit;
  late ToggleUnitActiveUseCase toggleUnitActive;
  late GetProductsUseCase getProducts;
  late GetProductByIdUseCase getProductById;
  late SaveProductUseCase saveProduct;
  late ToggleProductActiveUseCase toggleProductActive;

  setUp(() {
    clock = _FakeClock(DateTime(2026, 12, 4, 10, 0));
    unitsRepo = _InMemoryUnitsRepository();
    productsRepo = _InMemoryProductsRepository(unitsRepo);

    getUnits = GetUnitsUseCase(unitsRepo);
    createUnit = CreateUnitUseCase(unitsRepo, clock);
    toggleUnitActive = ToggleUnitActiveUseCase(unitsRepo);
    getProducts = GetProductsUseCase(productsRepo);
    getProductById = GetProductByIdUseCase(productsRepo);
    saveProduct = SaveProductUseCase(productsRepo, unitsRepo, clock);
    toggleProductActive = ToggleProductActiveUseCase(productsRepo, clock);
  });

  group('Units UseCases', () {
    test(
      'CreateUnitUseCase trims and collapses whitespace on creation',
      () async {
        final created = await createUnit('  كيس   كبير \t');

        expect(created.id, 1);
        expect(created.name, 'كيس كبير');
        expect(created.isActive, isTrue);
        expect(created.createdAt, clock.current);
      },
    );

    test(
      'CreateUnitUseCase rejects empty or whitespace-only unit names',
      () async {
        await expectLater(
          createUnit('   \t\n  '),
          throwsA(isA<ValidationFailure>()),
        );
        expect(await getUnits(), isEmpty);
      },
    );

    test('CreateUnitUseCase rejects duplicate and confusing unit names (whitespace, case, tatweel/diacritics)', () async {
      await createUnit('كيس كبير');
      await createUnit('Kg');

      await expectLater(
        createUnit('  كيس   كبير  '),
        throwsA(isA<DuplicateUnitFailure>()),
      );
      await expectLater(
        createUnit('كِيس كـبير'),
        throwsA(isA<DuplicateUnitFailure>()),
      );
      await expectLater(createUnit('kg'), throwsA(isA<DuplicateUnitFailure>()));
      await expectLater(createUnit('KG'), throwsA(isA<DuplicateUnitFailure>()));
    });

    test('ToggleUnitActiveUseCase disables/enables safely and GetUnitsUseCase filters active units', () async {
      final piece = await createUnit('حبة');
      final carton = await createUnit('كرتون');
      unitsRepo.referencedUnitIds.add(piece.id);

      final disabled = await toggleUnitActive(unitId: piece.id);
      expect(disabled.isActive, isFalse);

      final activeOnly = await getUnits(isActive: true);
      expect(activeOnly, <UnitOfMeasure>[carton]);

      final inactiveOnly = await getUnits(isActive: false);
      expect(inactiveOnly, <UnitOfMeasure>[disabled]);

      final reEnabled = await toggleUnitActive(
        unitId: piece.id,
        isActive: true,
      );
      expect(reEnabled.isActive, isTrue);

      // Idempotent when target matches current state.
      final unchanged = await toggleUnitActive(
        unitId: piece.id,
        isActive: true,
      );
      expect(unchanged.isActive, isTrue);
    });

    test(
      'ToggleUnitActiveUseCase throws NotFoundFailure for missing unit',
      () async {
        await expectLater(
          toggleUnitActive(unitId: 999),
          throwsA(isA<NotFoundFailure>()),
        );
      },
    );
  });

  group('Products UseCases', () {
    test(
      'SaveProductUseCase creates saleable and consumable products cleanly',
      () async {
        final kg = await createUnit('كيلو');

        final sugar = await saveProduct(
          name: '  سكر أبيض  ',
          productType: ProductType.saleable,
          unitId: kg.id,
          sellingPrice: const Money(1500),
          lowStockThreshold: ScaledQuantity.parseDecimal('5.5'),
        );

        expect(sugar.name, 'سكر أبيض');
        expect(sugar.productType, ProductType.saleable);
        expect(sugar.unitId, kg.id);
        expect(sugar.unitName, 'كيلو');
        expect(sugar.sellingPrice, const Money(1500));
        expect(sugar.lowStockThreshold, ScaledQuantity.parseDecimal('5.5'));
        expect(sugar.isActive, isTrue);

        // Zero threshold is valid; consumable clears any passed sellingPrice.
        final bags = await saveProduct(
          name: 'أكياس تغليف',
          productType: ProductType.consumable,
          unitId: kg.id,
          sellingPrice: const Money(999),
          lowStockThreshold: ScaledQuantity.zero,
        );

        expect(bags.productType, ProductType.consumable);
        expect(bags.sellingPrice, isNull);
        expect(bags.lowStockThreshold, ScaledQuantity.zero);

        // Saleable without sellingPrice is allowed.
        final rice = await saveProduct(
          name: 'أرز بسمتي',
          productType: ProductType.saleable,
          unitId: kg.id,
        );
        expect(rice.sellingPrice, isNull);
      },
    );

    test(
      'SaveProductUseCase enforces exact Arabic validation errors',
      () async {
        final piece = await createUnit('حبة');

        await expectLater(
          saveProduct(
            name: '   ',
            productType: ProductType.saleable,
            unitId: piece.id,
          ),
          throwsA(
            isA<EmptyProductNameFailure>().having(
              (e) => e.message,
              'message',
              'أدخل اسم المنتج.',
            ),
          ),
        );

        await expectLater(
          saveProduct(
            name: 'شاي',
            productType: ProductType.saleable,
            unitId: null,
          ),
          throwsA(isA<UnitRequiredFailure>()),
        );

        await expectLater(
          saveProduct(
            name: 'شاي',
            productType: ProductType.saleable,
            unitId: 999,
          ),
          throwsA(isA<NotFoundFailure>()),
        );

        await expectLater(
          saveProduct(
            name: 'شاي',
            productType: ProductType.saleable,
            unitId: piece.id,
            sellingPrice: Money.zero,
          ),
          throwsA(isA<InvalidPriceFailure>()),
        );

        await expectLater(
          saveProduct(
            name: 'شاي',
            productType: ProductType.saleable,
            unitId: piece.id,
            lowStockThreshold: const ScaledQuantity(-1),
          ),
          throwsA(isA<InvalidQuantityFailure>()),
        );

        await toggleUnitActive(unitId: piece.id, isActive: false);
        await expectLater(
          saveProduct(
            name: 'شاي',
            productType: ProductType.saleable,
            unitId: piece.id,
          ),
          throwsA(isA<InactiveEntityFailure>()),
        );
      },
    );

    test('SaveProductUseCase updates existing product, preserves deactivated current unit, and blocks changing sold product to consumable', () async {
      final piece = await createUnit('حبة');
      final box = await createUnit('صندوق');
      final created = await saveProduct(
        name: 'زيت طعام',
        productType: ProductType.saleable,
        unitId: piece.id,
        sellingPrice: const Money(3200),
      );

      await toggleUnitActive(unitId: piece.id, isActive: false);
      clock.current = DateTime(2026, 12, 4, 11, 0);

      // Editing price while keeping previously assigned inactive unit succeeds.
      final updated = await saveProduct(
        id: created.id,
        name: 'زيت طعام 1 لتر',
        productType: ProductType.saleable,
        unitId: piece.id,
        sellingPrice: const Money(3500),
      );
      expect(updated.name, 'زيت طعام 1 لتر');
      expect(updated.sellingPrice, const Money(3500));
      expect(updated.createdAt, created.createdAt);
      expect(updated.updatedAt, DateTime(2026, 12, 4, 11, 0));

      // Switching to a different inactive unit is blocked.
      await toggleUnitActive(unitId: box.id, isActive: false);
      await expectLater(
        saveProduct(
          id: created.id,
          name: 'زيت طعام 1 لتر',
          productType: ProductType.saleable,
          unitId: box.id,
        ),
        throwsA(isA<InactiveEntityFailure>()),
      );

      // Sold product cannot be switched to consumable.
      productsRepo.soldProductIds.add(created.id);
      await expectLater(
        saveProduct(
          id: created.id,
          name: 'زيت طعام 1 لتر',
          productType: ProductType.consumable,
          unitId: piece.id,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('GetProductsUseCase, GetProductByIdUseCase, and ToggleProductActiveUseCase filter and toggle status', () async {
      final unit = await createUnit('حبة');
      final p1 = await saveProduct(
        name: 'عصير مانجو',
        productType: ProductType.saleable,
        unitId: unit.id,
        sellingPrice: const Money(500),
      );
      final p2 = await saveProduct(
        name: 'أكواب ورقية',
        productType: ProductType.consumable,
        unitId: unit.id,
      );

      expect(await getProductById(p1.id), p1);
      expect(await getProductById(0), isNull);
      expect(await getProductById(999), isNull);

      expect(
        await getProducts(const ProductFilter(searchQuery: '  مانجو  ')),
        <Product>[p1],
      );
      expect(
        await getProducts(
          const ProductFilter(productType: ProductType.consumable),
        ),
        <Product>[p2],
      );

      clock.current = DateTime(2026, 12, 4, 12, 0);
      final disabled = await toggleProductActive(productId: p1.id);
      expect(disabled.isActive, isFalse);
      expect(disabled.updatedAt, DateTime(2026, 12, 4, 12, 0));

      expect(await getProducts(const ProductFilter(isActive: true)), <Product>[
        p2,
      ]);
      expect(await getProducts(const ProductFilter(isActive: false)), <Product>[
        disabled,
      ]);
      expect(await getProducts(const ProductFilter()), hasLength(2));

      await expectLater(
        toggleProductActive(productId: 999),
        throwsA(isA<NotFoundFailure>()),
      );
    });

    test(
      'enforces single-level variant invariants on SaveProductUseCase',
      () async {
        final piece = await createUnit('حبة');
        final box = await createUnit('كرتون');

        final chicken = await saveProduct(
          name: 'دجاج',
          productType: ProductType.saleable,
          unitId: piece.id,
          lowStockThreshold: ScaledQuantity.fromInt(10),
        );
        final consumable = await saveProduct(
          name: 'أكياس',
          productType: ProductType.consumable,
          unitId: box.id,
        );

        // Creating a variant inherits parent unit and drops lowStockThreshold.
        final medium = await saveProduct(
          name: 'دجاج وسط',
          productType: ProductType.saleable,
          unitId: box.id, // ignored; inherits parent unit
          sellingPrice: const Money(5000),
          lowStockThreshold: ScaledQuantity.fromInt(3),
          parentProductId: chicken.id,
        );
        expect(medium.isVariant, isTrue);
        expect(medium.parentProductId, chicken.id);
        expect(medium.parentProductName, 'دجاج');
        expect(medium.unitId, piece.id);
        expect(medium.lowStockThreshold, isNull);

        // Variant cannot be consumable.
        await expectLater(
          saveProduct(
            name: 'دجاج صغير',
            productType: ProductType.consumable,
            unitId: piece.id,
            parentProductId: chicken.id,
          ),
          throwsA(isA<ValidationFailure>()),
        );

        // Variant cannot point to another variant (one level only).
        await expectLater(
          saveProduct(
            name: 'دجاج وسط خاص',
            productType: ProductType.saleable,
            unitId: piece.id,
            parentProductId: medium.id,
          ),
          throwsA(isA<ValidationFailure>()),
        );

        // Variant cannot point to a consumable parent.
        await expectLater(
          saveProduct(
            name: 'كيس كبير',
            productType: ProductType.saleable,
            unitId: box.id,
            parentProductId: consumable.id,
          ),
          throwsA(isA<ValidationFailure>()),
        );

        // Parent with variants cannot change unit or become consumable or variant.
        await expectLater(
          saveProduct(
            id: chicken.id,
            name: 'دجاج',
            productType: ProductType.saleable,
            unitId: box.id,
          ),
          throwsA(isA<ValidationFailure>()),
        );
        await expectLater(
          saveProduct(
            id: chicken.id,
            name: 'دجاج',
            productType: ProductType.consumable,
            unitId: piece.id,
          ),
          throwsA(isA<ValidationFailure>()),
        );
        await expectLater(
          saveProduct(
            id: chicken.id,
            name: 'دجاج',
            productType: ProductType.saleable,
            unitId: piece.id,
            parentProductId: consumable.id,
          ),
          throwsA(isA<ValidationFailure>()),
        );
      },
    );
  });
}
