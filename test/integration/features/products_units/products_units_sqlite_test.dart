import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/products_units/data/datasources/products_dao.dart';
import 'package:stock_sales_management_system/features/products_units/data/datasources/units_dao.dart';
import 'package:stock_sales_management_system/features/products_units/data/repositories/products_repository_impl.dart';
import 'package:stock_sales_management_system/features/products_units/data/repositories/units_repository_impl.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_filter.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/create_unit_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_product_by_id_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_products_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_units_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/save_product_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/toggle_product_active_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/toggle_unit_active_usecase.dart';

class _FixedClock implements Clock {
  _FixedClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;
}

class _TempRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TempRootDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase appDb;
  late UnitsDao unitsDao;
  late ProductsDao productsDao;
  late UnitsRepositoryImpl unitsRepo;
  late ProductsRepositoryImpl productsRepo;
  late _FixedClock clock;

  late GetUnitsUseCase getUnits;
  late CreateUnitUseCase createUnit;
  late ToggleUnitActiveUseCase toggleUnitActive;
  late GetProductsUseCase getProducts;
  late GetProductByIdUseCase getProductById;
  late SaveProductUseCase saveProduct;
  late ToggleProductActiveUseCase toggleProductActive;

  setUp(() async {
    appDb = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await appDb.open();
    clock = _FixedClock(DateTime(2026, 12, 4, 9, 30));
    unitsDao = UnitsDao(appDb);
    productsDao = ProductsDao(appDb);
    unitsRepo = UnitsRepositoryImpl(unitsDao);
    productsRepo = ProductsRepositoryImpl(productsDao);

    getUnits = GetUnitsUseCase(unitsRepo);
    createUnit = CreateUnitUseCase(unitsRepo, clock);
    toggleUnitActive = ToggleUnitActiveUseCase(unitsRepo);
    getProducts = GetProductsUseCase(productsRepo);
    getProductById = GetProductByIdUseCase(productsRepo);
    saveProduct = SaveProductUseCase(productsRepo, unitsRepo, clock);
    toggleProductActive = ToggleProductActiveUseCase(productsRepo, clock);
  });

  tearDown(() async {
    await appDb.close();
  });

  group('SQLite Units integration', () {
    test(
      'creates units with auto-ID and rejects duplicate/confusing names',
      () async {
        final u1 = await createUnit('  كيس   كبير  ');
        final u2 = await createUnit('Kg');

        expect(u1.id, greaterThan(0));
        expect(u1.name, 'كيس كبير');
        expect(u1.isActive, isTrue);
        expect(u2.id, greaterThan(u1.id));

        await expectLater(
          createUnit('كيس كبير'),
          throwsA(isA<DuplicateUnitFailure>()),
        );
        await expectLater(
          createUnit('kg'),
          throwsA(isA<DuplicateUnitFailure>()),
        );

        // Direct repository insert also maps SQLite unique index violation.
        await expectLater(
          unitsRepo.create(name: '  KG ', createdAt: clock.now()),
          throwsA(isA<DuplicateUnitFailure>()),
        );
      },
    );

    test('prevents hard delete of units referenced by products and supports disabling instead', () async {
      final referencedUnit = await createUnit('حبة');
      final unreferencedUnit = await createUnit('طن');

      await saveProduct(
        name: 'شاي أحمر',
        productType: ProductType.saleable,
        unitId: referencedUnit.id,
        sellingPrice: const Money(500),
      );

      expect(await unitsRepo.isUnitReferenced(referencedUnit.id), isTrue);
      expect(await unitsRepo.isUnitReferenced(unreferencedUnit.id), isFalse);

      await expectLater(
        unitsRepo.deleteUnit(referencedUnit.id),
        throwsA(isA<CannotDeleteReferencedRecordFailure>()),
      );

      // Disabling a referenced unit succeeds and preserves historical links.
      final disabled = await toggleUnitActive(unitId: referencedUnit.id);
      expect(disabled.isActive, isFalse);
      expect(await getUnits(isActive: true), <Object>[unreferencedUnit]);

      // Unreferenced unit can be deleted cleanly when unused.
      await unitsRepo.deleteUnit(unreferencedUnit.id);
      expect(await unitsRepo.getById(unreferencedUnit.id), isNull);
    });
  });

  group('SQLite Products integration', () {
    test('performs full product CRUD with integer Money/ScaledQuantity and consumable null price constraint', () async {
      final kg = await createUnit('كيلو');

      final sugar = await saveProduct(
        name: 'سكر أبيض',
        productType: ProductType.saleable,
        unitId: kg.id,
        sellingPrice: const Money(1500),
        lowStockThreshold: ScaledQuantity.parseDecimal('2.5'),
      );

      expect(sugar.unitName, 'كيلو');
      expect(sugar.sellingPrice, const Money(1500));
      expect(sugar.lowStockThreshold, const ScaledQuantity(2500));

      // Verify raw SQLite row uses INTEGER minor/scaled columns.
      final db = await appDb.database;
      final rawRows = await db.query(
        DbTables.products,
        where: 'id = ?',
        whereArgs: <Object?>[sugar.id],
      );
      expect(rawRows.single['selling_price_minor'], 1500);
      expect(rawRows.single['low_stock_threshold'], 2500);

      // Updating saleable -> consumable clears selling_price_minor to NULL.
      clock.current = DateTime(2026, 12, 4, 11, 15);
      final converted = await saveProduct(
        id: sugar.id,
        name: 'سكر استخدام داخلي',
        productType: ProductType.consumable,
        unitId: kg.id,
        sellingPrice: const Money(1500),
        lowStockThreshold: ScaledQuantity.zero,
      );
      expect(converted.productType, ProductType.consumable);
      expect(converted.sellingPrice, isNull);
      expect(converted.lowStockThreshold, ScaledQuantity.zero);

      final loaded = await getProductById(sugar.id);
      expect(loaded, converted);

      // SQLite CHECK constraint forbids non-null selling_price_minor on consumable.
      await expectLater(
        db.insert(DbTables.products, <String, Object?>{
          'name': 'كيس مخالفة',
          'product_type': 'consumable',
          'unit_id': kg.id,
          'selling_price_minor': 100,
          'is_active': 1,
          'created_at': '2026-12-04T10:00:00.000',
          'updated_at': '2026-12-04T10:00:00.000',
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('searches safely (escaping LIKE wildcards) and filters by type and active status', () async {
      final unit = await createUnit('علبة');

      final p1 = await saveProduct(
        name: 'خصم 100% عصير',
        productType: ProductType.saleable,
        unitId: unit.id,
        sellingPrice: const Money(750),
      );
      final p2 = await saveProduct(
        name: 'مناديل ورقية',
        productType: ProductType.consumable,
        unitId: unit.id,
      );
      final p3 = await saveProduct(
        name: 'مياه معدنية',
        productType: ProductType.saleable,
        unitId: unit.id,
        sellingPrice: const Money(200),
      );
      await toggleProductActive(productId: p3.id, isActive: false);

      // '%' literal must match only 'خصم 100% عصير', not all rows.
      final percentResults = await getProducts(
        const ProductFilter(searchQuery: '%'),
      );
      expect(percentResults, hasLength(1));
      expect(percentResults.single.id, p1.id);

      final saleableActive = await getProducts(
        const ProductFilter(productType: ProductType.saleable, isActive: true),
      );
      expect(saleableActive.map((p) => p.id), <int>[p1.id]);

      final consumableAll = await getProducts(
        const ProductFilter(productType: ProductType.consumable),
      );
      expect(consumableAll.map((p) => p.id), <int>[p2.id]);

      final inactiveOnly = await getProducts(
        const ProductFilter(isActive: false),
      );
      expect(inactiveOnly.map((p) => p.id), <int>[p3.id]);

      final allProducts = await getProducts(const ProductFilter());
      expect(allProducts, hasLength(3));
    });

    test('prevents hard delete of products referenced in stock_movement_lines or sale_lines and disables cleanly instead', () async {
      final unit = await createUnit('حبة');
      final stockProduct = await saveProduct(
        name: 'دقيق أبيض',
        productType: ProductType.saleable,
        unitId: unit.id,
        sellingPrice: const Money(2500),
      );
      final soldProduct = await saveProduct(
        name: 'زيت ذرة',
        productType: ProductType.saleable,
        unitId: unit.id,
        sellingPrice: const Money(4000),
      );
      final unusedProduct = await saveProduct(
        name: 'ملح طعام',
        productType: ProductType.saleable,
        unitId: unit.id,
        sellingPrice: const Money(300),
      );

      final db = await appDb.database;
      const nowIso = '2026-12-04T10:00:00.000';

      // Insert a stock_movement_lines reference for stockProduct.
      final movementId = await db.insert(
        DbTables.stockMovements,
        <String, Object?>{
          'movement_type': 'opening',
          'direction': 'in',
          'occurred_at': nowIso,
          'created_by': 1,
          'status': 'posted',
          'created_at': nowIso,
        },
      );
      await db.insert(DbTables.stockMovementLines, <String, Object?>{
        'movement_id': movementId,
        'product_id': stockProduct.id,
        'quantity': 10000,
      });

      // Insert a sale_lines reference for soldProduct.
      final saleId = await db.insert(DbTables.sales, <String, Object?>{
        'invoice_number': 'INV-20261204-0001',
        'occurred_at': nowIso,
        'created_by': 1,
        'status': 'posted',
        'total_minor': 4000,
        'created_at': nowIso,
      });
      await db.insert(DbTables.saleLines, <String, Object?>{
        'sale_id': saleId,
        'product_id': soldProduct.id,
        'quantity': 1000,
        'unit_price_minor': 4000,
        'line_total_minor': 4000,
      });

      expect(await productsRepo.isProductReferenced(stockProduct.id), isTrue);
      expect(await productsRepo.isProductReferenced(soldProduct.id), isTrue);
      expect(await productsRepo.isProductReferenced(unusedProduct.id), isFalse);

      // Also unit referenced transitively through products/ledger lines.
      expect(await unitsRepo.isUnitReferenced(unit.id), isTrue);

      // Hard delete is rejected for referenced products.
      await expectLater(
        productsRepo.deleteProduct(stockProduct.id),
        throwsA(isA<CannotDeleteReferencedRecordFailure>()),
      );
      await expectLater(
        productsRepo.deleteProduct(soldProduct.id),
        throwsA(isA<CannotDeleteReferencedRecordFailure>()),
      );

      // Changing a sold product to consumable is blocked.
      await expectLater(
        saveProduct(
          id: soldProduct.id,
          name: soldProduct.name,
          productType: ProductType.consumable,
          unitId: unit.id,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Disabling referenced products succeeds cleanly.
      final disabledStock = await toggleProductActive(
        productId: stockProduct.id,
      );
      expect(disabledStock.isActive, isFalse);

      final disabledSold = await toggleProductActive(productId: soldProduct.id);
      expect(disabledSold.isActive, isFalse);

      // Unreferenced product can be deleted if not in any ledger lines.
      await productsRepo.deleteProduct(unusedProduct.id);
      expect(await getProductById(unusedProduct.id), isNull);
    });

    test('Riverpod DI providers wire cleanly against AppDatabase', () async {
      final tempDir = Directory.systemTemp.createTempSync('pu_di_test_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          for (var attempt = 0; attempt < 20; attempt++) {
            try {
              tempDir.deleteSync(recursive: true);
              return;
            } on FileSystemException {
              if (attempt == 19) rethrow;
              await Future<void>.delayed(const Duration(milliseconds: 25));
            }
          }
        }
      });

      final container = ProviderContainer(
        overrides: [
          appRootDirectoryProvider.overrideWithValue(
            _TempRootDirectoryProvider(tempDir),
          ),
          databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
        ],
      );

      final createUnitUc = await container.read(
        createUnitUseCaseProvider.future,
      );
      final saveProductUc = await container.read(
        saveProductUseCaseProvider.future,
      );
      final getProductsUc = await container.read(
        getProductsUseCaseProvider.future,
      );

      final unit = await createUnitUc('كرتون');
      final product = await saveProductUc(
        name: 'مياه 24 عبوة',
        productType: ProductType.saleable,
        unitId: unit.id,
        sellingPrice: const Money(3600),
      );

      final list = await getProductsUc(const ProductFilter(isActive: true));
      expect(list, <Object>[product]);

      container.dispose();
      await Future<void>.delayed(Duration.zero);
    });
  });
}
