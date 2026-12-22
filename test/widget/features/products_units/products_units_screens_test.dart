import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/core/router/app_router.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';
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
import 'package:stock_sales_management_system/features/products_units/presentation/screens/product_form_screen.dart';
import 'package:stock_sales_management_system/features/products_units/presentation/screens/products_list_screen.dart';
import 'package:stock_sales_management_system/features/products_units/presentation/screens/units_screen.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

class _FakeUnitsRepository implements UnitsRepository {
  final List<UnitOfMeasure> units = <UnitOfMeasure>[];
  int _nextId = 1;

  @override
  Future<List<UnitOfMeasure>> getAll({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    return units
        .where((u) => isActive == null || u.isActive == isActive)
        .toList(growable: false);
  }

  @override
  Future<UnitOfMeasure?> getById(int id, {TransactionContext? tx}) async {
    for (final u in units) {
      if (u.id == id) return u;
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
    units.add(unit);
    return unit;
  }

  @override
  Future<UnitOfMeasure> setActive({
    required int id,
    required bool isActive,
    TransactionContext? tx,
  }) async {
    final idx = units.indexWhere((u) => u.id == id);
    if (idx == -1) throw const NotFoundFailure();
    final updated = units[idx].copyWith(isActive: isActive);
    units[idx] = updated;
    return updated;
  }

  @override
  Future<bool> isUnitReferenced(int id, {TransactionContext? tx}) async =>
      false;

  @override
  Future<void> deleteUnit(int id, {TransactionContext? tx}) async {}
}

class _FakeProductsRepository implements ProductsRepository {
  _FakeProductsRepository(this._unitsRepo);

  final _FakeUnitsRepository _unitsRepo;
  final List<Product> products = <Product>[];
  int _nextId = 1;

  @override
  Future<List<Product>> getProducts(
    ProductFilter filter, {
    TransactionContext? tx,
  }) async {
    final q = filter.searchQuery.trim().toLowerCase();
    return products
        .where((p) {
          if (filter.isActive != null && p.isActive != filter.isActive) {
            return false;
          }
          if (filter.productType != null &&
              p.productType != filter.productType) {
            return false;
          }
          if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<Product?> getById(int id, {TransactionContext? tx}) async {
    for (final p in products) {
      if (p.id == id) return p;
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
    final unit = await _unitsRepo.getById(unitId, tx: tx);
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
    products.add(product);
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
    final idx = products.indexWhere((p) => p.id == id);
    if (idx == -1) throw const NotFoundFailure();
    final unit = await _unitsRepo.getById(unitId, tx: tx);
    final parent = parentProductId == null
        ? null
        : await getById(parentProductId, tx: tx);
    final updated = products[idx].copyWith(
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
    products[idx] = updated;
    return updated;
  }

  @override
  Future<Product> setActive({
    required int id,
    required bool isActive,
    required DateTime updatedAt,
    TransactionContext? tx,
  }) async {
    final idx = products.indexWhere((p) => p.id == id);
    if (idx == -1) throw const NotFoundFailure();
    final updated = products[idx].copyWith(
      isActive: isActive,
      updatedAt: updatedAt,
    );
    products[idx] = updated;
    return updated;
  }

  @override
  Future<bool> isProductReferenced(int id, {TransactionContext? tx}) async =>
      false;

  @override
  Future<bool> hasVariants(int id, {TransactionContext? tx}) async =>
      products.any((p) => p.parentProductId == id);

  @override
  Future<bool> hasSaleLines(int id, {TransactionContext? tx}) async => false;

  @override
  Future<void> deleteProduct(int id, {TransactionContext? tx}) async {}
}

class _TestHarness {
  _TestHarness() {
    final clock = _FixedClock(DateTime(2026, 12, 4, 10, 0));
    unitsRepo = _FakeUnitsRepository();
    productsRepo = _FakeProductsRepository(unitsRepo);

    overrides = [
      getUnitsUseCaseProvider.overrideWith(
        (_) async => GetUnitsUseCase(unitsRepo),
      ),
      createUnitUseCaseProvider.overrideWith(
        (_) async => CreateUnitUseCase(unitsRepo, clock),
      ),
      toggleUnitActiveUseCaseProvider.overrideWith(
        (_) async => ToggleUnitActiveUseCase(unitsRepo),
      ),
      getProductsUseCaseProvider.overrideWith(
        (_) async => GetProductsUseCase(productsRepo),
      ),
      getProductByIdUseCaseProvider.overrideWith(
        (_) async => GetProductByIdUseCase(productsRepo),
      ),
      saveProductUseCaseProvider.overrideWith(
        (_) async => SaveProductUseCase(productsRepo, unitsRepo, clock),
      ),
      toggleProductActiveUseCaseProvider.overrideWith(
        (_) async => ToggleProductActiveUseCase(productsRepo, clock),
      ),
    ];
  }

  late final _FakeUnitsRepository unitsRepo;
  late final _FakeProductsRepository productsRepo;
  late final List<dynamic> overrides;

  Widget wrapScreen(Widget child) {
    return ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light,
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );
  }

  Widget wrapRouter(String initialLocation) {
    final router = createAppRouter(initialLocation: initialLocation);
    return ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp.router(
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light,
        routerConfig: router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}

void main() {
  group('UnitsScreen widget tests', () {
    testWidgets(
      'uses RTL layout, validates empty/duplicate unit names, creates units, and toggles active status',
      (tester) async {
        final harness = _TestHarness();
        await tester.pumpWidget(harness.wrapScreen(const UnitsScreen()));
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.byType(UnitsScreen))),
          TextDirection.rtl,
        );

        // Empty submission shows Arabic validation message.
        await tester.tap(find.text('إضافة وحدة'));
        await tester.pumpAndSettle();
        expect(find.text('أدخل اسم وحدة القياس.'), findsOneWidget);

        // Create unit 'حبة'.
        await tester.enterText(find.byType(TextFormField), 'حبة');
        await tester.tap(find.text('إضافة وحدة'));
        await tester.pumpAndSettle();

        expect(find.text('حبة'), findsOneWidget);
        expect(find.text('المعرّف: #1'), findsOneWidget);
        expect(find.text('نشطة'), findsOneWidget);

        // Duplicate/confusing unit shows duplicate message.
        await tester.enterText(find.byType(TextFormField), '  حـبة  ');
        await tester.tap(find.text('إضافة وحدة'));
        await tester.pumpAndSettle();
        expect(find.text(AppErrorMessages.duplicateUnit), findsOneWidget);

        // Disable unit via confirmation dialog.
        await tester.tap(find.text('تعطيل'));
        await tester.pumpAndSettle();
        expect(find.text('تعطيل وحدة القياس'), findsOneWidget);

        await tester.tap(find.widgetWithText(DangerButton, 'تعطيل'));
        await tester.pumpAndSettle();
        expect(find.text('معطلة'), findsOneWidget);
        expect(find.text('تفعيل'), findsOneWidget);

        // Re-enable unit.
        await tester.tap(find.text('تفعيل'));
        await tester.pumpAndSettle();
        expect(find.text('نشطة'), findsOneWidget);
      },
    );
  });

  group('ProductFormScreen widget tests', () {
    testWidgets(
      'enforces RTL, hides and clears selling price for consumable, validates empty name, and shows zero purchase/cost fields',
      (tester) async {
        final harness = _TestHarness();
        await harness.unitsRepo.create(
          name: 'كيس',
          createdAt: DateTime(2026, 12, 4, 9, 0),
        );
        await harness.unitsRepo.create(
          name: 'كرتون',
          createdAt: DateTime(2026, 12, 4, 9, 0),
        );

        await tester.pumpWidget(harness.wrapScreen(const ProductFormScreen()));
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.byType(ProductFormScreen))),
          TextDirection.rtl,
        );

        // Zero purchase or cost fields anywhere on form.
        expect(find.textContaining('شراء'), findsNothing);
        expect(find.textContaining('تكلفة'), findsNothing);

        // Label-above-field verified for name input.
        final nameLabelBottom = tester
            .getBottomLeft(find.text('اسم المنتج'))
            .dy;
        final nameInputTop = tester
            .getTopLeft(find.byType(TextFormField).first)
            .dy;
        expect(nameLabelBottom, lessThan(nameInputTop));

        // Submitting empty name displays canonical validation message.
        final formScrollable = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('حفظ المنتج'),
          200,
          scrollable: formScrollable,
        );
        await tester.tap(find.text('حفظ المنتج'));
        await tester.pumpAndSettle();
        expect(find.text('أدخل اسم المنتج.'), findsOneWidget);

        // Selling price field is visible when saleable; enter a price.
        final priceFieldFinder = find.byKey(
          const ValueKey<String>('selling-price-field'),
        );
        expect(priceFieldFinder, findsOneWidget);
        expect(find.text('YER'), findsOneWidget);
        await tester.enterText(
          find.descendant(
            of: priceFieldFinder,
            matching: find.byType(TextFormField),
          ),
          '1500',
        );
        await tester.pump();

        // Low-stock threshold shows selected unit badge ('كيس').
        final thresholdFinder = find.byKey(
          const ValueKey<String>('low-stock-threshold-field'),
        );
        expect(
          find.descendant(of: thresholdFinder, matching: find.text('كيس')),
          findsOneWidget,
        );

        // Switch to consumable -> selling price field disappears and is cleared.
        await tester.tap(find.text('مستلزم استهلاكي'));
        await tester.pumpAndSettle();
        expect(priceFieldFinder, findsNothing);

        // Switch back to saleable -> previously entered selling price was cleared.
        await tester.tap(find.text('بضاعة قابلة للبيع'));
        await tester.pumpAndSettle();
        expect(priceFieldFinder, findsOneWidget);
        final priceTextField = tester.widget<TextFormField>(
          find.descendant(
            of: priceFieldFinder,
            matching: find.byType(TextFormField),
          ),
        );
        expect(priceTextField.controller?.text, isEmpty);

        // Save consumable product with name and threshold.
        await tester.tap(find.text('مستلزم استهلاكي'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).first, 'أكياس تغليف');
        await tester.enterText(
          find.descendant(
            of: thresholdFinder,
            matching: find.byType(TextFormField),
          ),
          '10',
        );
        await tester.scrollUntilVisible(
          find.text('حفظ المنتج'),
          200,
          scrollable: formScrollable,
        );
        await tester.tap(find.text('حفظ المنتج'));
        await tester.pumpAndSettle();

        expect(harness.productsRepo.products, hasLength(1));
        final saved = harness.productsRepo.products.single;
        expect(saved.name, 'أكياس تغليف');
        expect(saved.productType, ProductType.consumable);
        expect(saved.sellingPrice, isNull);
        expect(saved.lowStockThreshold, ScaledQuantity.fromInt(10));
      },
    );
  });

  group('ProductsListScreen & routing widget tests', () {
    testWidgets(
      'renders products, filters by search/type/active toggle, disables/enables, and navigates to add/edit',
      (tester) async {
        final harness = _TestHarness();
        final kg = await harness.unitsRepo.create(
          name: 'كيلو',
          createdAt: DateTime(2026, 12, 4, 9, 0),
        );
        await harness.productsRepo.create(
          name: 'سكر أبيض',
          productType: ProductType.saleable,
          unitId: kg.id,
          sellingPrice: const Money(1500),
          lowStockThreshold: ScaledQuantity.fromInt(5),
          isActive: true,
          createdAt: DateTime(2026, 12, 4, 9, 0),
          updatedAt: DateTime(2026, 12, 4, 9, 0),
        );
        await harness.productsRepo.create(
          name: 'أكياس تغليف',
          productType: ProductType.consumable,
          unitId: kg.id,
          sellingPrice: null,
          isActive: true,
          createdAt: DateTime(2026, 12, 4, 9, 0),
          updatedAt: DateTime(2026, 12, 4, 9, 0),
        );
        await harness.productsRepo.create(
          name: 'منتج قديم معطل',
          productType: ProductType.saleable,
          unitId: kg.id,
          sellingPrice: const Money(900),
          isActive: false,
          createdAt: DateTime(2026, 12, 4, 9, 0),
          updatedAt: DateTime(2026, 12, 4, 9, 0),
        );

        await tester.pumpWidget(harness.wrapRouter(AppRoutes.products));
        await tester.pumpAndSettle();

        expect(find.byType(ProductsListScreen), findsOneWidget);
        expect(find.text('سكر أبيض'), findsOneWidget);
        expect(find.text('أكياس تغليف'), findsOneWidget);
        // Active-only is on by default so disabled product is hidden.
        expect(find.text('منتج قديم معطل'), findsNothing);
        expect(find.textContaining('1,500 ر.ي'), findsOneWidget);
        expect(find.textContaining('5 كيلو'), findsOneWidget);

        // Filter chips: consumable only.
        await tester.tap(find.text('مستلزمات استهلاكية'));
        await tester.pumpAndSettle();
        expect(find.text('أكياس تغليف'), findsOneWidget);
        expect(find.text('سكر أبيض'), findsNothing);

        // Back to all types ('الكل').
        await tester.tap(find.text('الكل'));
        await tester.pumpAndSettle();
        expect(find.text('سكر أبيض'), findsOneWidget);
        expect(find.text('أكياس تغليف'), findsOneWidget);

        // Search by name.
        await tester.enterText(find.byType(TextField).first, 'سكر');
        await tester.pumpAndSettle();
        expect(find.text('سكر أبيض'), findsOneWidget);
        expect(find.text('أكياس تغليف'), findsNothing);

        // Clear search.
        await tester.tap(find.byIcon(LucideIcons.x));
        await tester.pumpAndSettle();
        expect(find.text('أكياس تغليف'), findsOneWidget);

        // Toggle active-only switch off to show disabled products too.
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        final listScrollable = find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('منتج قديم معطل'),
          200,
          scrollable: listScrollable,
        );
        expect(find.text('منتج قديم معطل'), findsOneWidget);
        expect(find.text('معطل'), findsOneWidget);

        // Toggle back to active-only and navigate to edit screen.
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('تعديل').first,
          -200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text('تعديل').first);
        await tester.pumpAndSettle();

        expect(find.text('تعديل منتج'), findsOneWidget);
        await tester.tap(find.byIcon(LucideIcons.arrowRight));
        await tester.pumpAndSettle();
        expect(find.byType(ProductsListScreen), findsOneWidget);

        // Navigate to new product screen via FAB.
        await tester.tap(find.text('إضافة منتج'));
        await tester.pumpAndSettle();
        expect(find.byType(ProductFormScreen), findsOneWidget);
        expect(find.text('إضافة منتج'), findsWidgets);

        await tester.enterText(find.byType(TextFormField).first, 'شاي أخضر');
        await tester.pumpAndSettle();
        final addFormScrollable = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('حفظ المنتج'),
          200,
          scrollable: addFormScrollable,
        );
        await tester.ensureVisible(find.text('حفظ المنتج'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حفظ المنتج'));
        await tester.pumpAndSettle();

        expect(find.byType(ProductsListScreen), findsOneWidget);
        expect(find.text('تمت إضافة المنتج "شاي أخضر".'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        final refreshedListScrollable = find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('شاي أخضر'),
          200,
          scrollable: refreshedListScrollable,
        );
        expect(find.text('شاي أخضر'), findsOneWidget);

        // Disable 'شاي أخضر' via confirmation dialog.
        final productCard = find.ancestor(
          of: find.text('شاي أخضر'),
          matching: find.byType(AppCard),
        );
        final disableButton = find.descendant(
          of: productCard,
          matching: find.text('تعطيل'),
        );
        await tester.scrollUntilVisible(
          disableButton,
          200,
          scrollable: refreshedListScrollable,
        );
        await tester.ensureVisible(disableButton);
        await tester.pumpAndSettle();
        await tester.tap(disableButton);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(DangerButton, 'تعطيل'));
        await tester.pumpAndSettle();

        expect(find.text('شاي أخضر'), findsNothing);
      },
    );
  });
}
