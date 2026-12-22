import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/home_providers.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/repositories/cashbox_repository.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_current_cash_balance_usecase.dart';
import 'package:stock_sales_management_system/features/home/domain/usecases/get_home_dashboard_summary_usecase.dart';
import 'package:stock_sales_management_system/features/home/presentation/screens/home_screen.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_stock_summaries_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_app_settings_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_users_usecase.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

class _StubCashboxRepo implements CashboxRepository {
  @override
  Future<Money> getCurrentBalance({dynamic tx}) async => const Money(12500);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubInventoryRepo implements InventoryRepository {
  @override
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    dynamic tx,
  }) async {
    return <ProductStockSummary>[
      ProductStockSummary(
        productId: 1,
        productName: 'حليب مجفف',
        productType: ProductType.saleable,
        unitName: 'علبة',
        currentBalance: ScaledQuantity.fromInt(2),
        lowStockThreshold: ScaledQuantity.fromInt(5),
        hasOpeningBalance: true,
        isLowStock: true,
        isActive: true,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubSettingsRepo implements SettingsRepository {
  @override
  Future<AppSettingsState> getAppSettings() async => const AppSettingsState(
    activeUserId: 1,
    requireReceiptDocument: false,
    currency: 'YER',
    schemaVersion: 1,
  );

  @override
  Future<List<LocalUser>> getUsers() async => const <LocalUser>[
    LocalUser(id: 1, displayName: 'المستخدم الرئيسي', isActive: true),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'HomeScreen displays cash balance, low-stock alert, 7 shortcuts, zero profit/COGS text, and routes cleanly',
    (tester) async {
      final router = GoRouter(
        initialLocation: AppRoutes.home,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: '/sales/new',
            builder: (context, state) =>
                const Scaffold(body: Text('sales_new')),
          ),
          GoRoute(
            path: '/stock/receipt',
            builder: (context, state) =>
                const Scaffold(body: Text('stock_receipt')),
          ),
          GoRoute(
            path: '/stock/issue',
            builder: (context, state) =>
                const Scaffold(body: Text('stock_issue')),
          ),
          GoRoute(
            path: '/stock/transfer',
            builder: (context, state) =>
                const Scaffold(body: Text('stock_transfer')),
          ),
          GoRoute(
            path: '/cashbox/expense/new',
            builder: (context, state) =>
                const Scaffold(body: Text('cashbox_expense')),
          ),
          GoRoute(
            path: '/cashbox/deposit/new',
            builder: (context, state) =>
                const Scaffold(body: Text('cashbox_deposit')),
          ),
          GoRoute(
            path: AppRoutes.reports,
            builder: (context, state) => const Scaffold(body: Text('reports')),
          ),
          GoRoute(
            path: AppRoutes.more,
            builder: (context, state) => const Scaffold(body: Text('more')),
          ),
        ],
      );

      final fakeUseCase = GetHomeDashboardSummaryUseCase(
        getCurrentCashBalance: GetCurrentCashBalanceUseCase(_StubCashboxRepo()),
        getStockSummaries: GetStockSummariesUseCase(_StubInventoryRepo()),
        getAppSettings: GetAppSettingsUseCase(_StubSettingsRepo()),
        getUsers: GetUsersUseCase(_StubSettingsRepo()),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            getHomeDashboardSummaryUseCaseProvider.overrideWith(
              (ref) async => fakeUseCase,
            ),
          ],
          child: MaterialApp.router(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('12,500 ر.ي'), findsOneWidget);
      expect(find.text('المنتجات النشطة'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('مخزون منخفض'), findsOneWidget);
      expect(find.text('حليب مجفف'), findsOneWidget);

      // All 7 shortcuts present.
      expect(find.text('بيع جديد'), findsOneWidget);
      expect(find.text('توريد'), findsOneWidget);
      expect(find.text('تصريف'), findsOneWidget);
      expect(find.text('تحويل مخزني'), findsOneWidget);
      expect(find.text('مصروف'), findsOneWidget);
      expect(find.text('إيداع بنكي'), findsOneWidget);
      expect(find.text('تقرير اليوم'), findsOneWidget);

      // Zero profit or COGS indicators.
      expect(find.textContaining('ربح'), findsNothing);
      expect(find.textContaining('أرباح'), findsNothing);
      expect(find.textContaining('تكلفة'), findsNothing);

      // Test navigation to /sales/new, /stock/transfer, /cashbox/deposit/new, and /more.
      await tester.tap(find.text('بيع جديد'));
      await tester.pumpAndSettle();
      expect(find.text('sales_new'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('تحويل مخزني'));
      await tester.tap(find.text('تحويل مخزني'));
      await tester.pumpAndSettle();
      expect(find.text('stock_transfer'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('إيداع بنكي'));
      await tester.tap(find.text('إيداع بنكي'));
      await tester.pumpAndSettle();
      expect(find.text('cashbox_deposit'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('المزيد'));
      await tester.pumpAndSettle();
      expect(find.text('more'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeScreen central working date card shows custom-date alert/reset and respects enableCentralWorkingDate setting',
    (tester) async {
      final fixedToday = DateTime(2026, 12, 8, 10, 0);
      var enableCentral = true;

      final router = GoRouter(
        initialLocation: AppRoutes.home,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomeScreen(),
          ),
        ],
      );

      final fakeSettings = _ToggleableSettingsRepo(() => enableCentral);
      final fakeUseCase = GetHomeDashboardSummaryUseCase(
        getCurrentCashBalance: GetCurrentCashBalanceUseCase(_StubCashboxRepo()),
        getStockSummaries: GetStockSummariesUseCase(_StubInventoryRepo()),
        getAppSettings: GetAppSettingsUseCase(fakeSettings),
        getUsers: GetUsersUseCase(fakeSettings),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(_FixedClock(fixedToday)),
            getHomeDashboardSummaryUseCaseProvider.overrideWith(
              (ref) async => fakeUseCase,
            ),
          ],
          child: MaterialApp.router(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('central_working_date_card')),
        findsOneWidget,
      );
      expect(find.text('2026-12-08'), findsOneWidget);
      expect(find.byKey(const Key('central_date_reset_button')), findsNothing);

      // Change central working date to another day -> shows warning & reset button.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      container
          .read(centralWorkingDateProvider.notifier)
          .setDate(DateTime(2026, 12, 5));
      await tester.pumpAndSettle();

      expect(find.text('2026-12-05'), findsOneWidget);
      expect(
        find.byKey(const Key('central_date_reset_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('central_date_reset_button')));
      await tester.pumpAndSettle();
      expect(find.text('2026-12-08'), findsOneWidget);
      expect(find.byKey(const Key('central_date_reset_button')), findsNothing);

      // Disabling central working date hides the card completely.
      enableCentral = false;
      container.read(settingsVersionProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('central_working_date_card')), findsNothing);
    },
  );

  testWidgets(
    'HomeScreen hides low-stock alerts section when alerts are empty or disabled in settings',
    (tester) async {
      final fixedToday = DateTime(2026, 12, 8, 10, 0);
      var enableLowStockAlerts = true;
      var withLowStock = false;

      final router = GoRouter(
        initialLocation: AppRoutes.home,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomeScreen(),
          ),
        ],
      );

      final fakeSettings = _ToggleableSettingsRepo(
        () => true,
        readLowStockAlertsEnabled: () => enableLowStockAlerts,
      );
      final fakeUseCase = GetHomeDashboardSummaryUseCase(
        getCurrentCashBalance: GetCurrentCashBalanceUseCase(_StubCashboxRepo()),
        getStockSummaries: GetStockSummariesUseCase(
          _DynamicStubInventoryRepo(() => withLowStock),
        ),
        getAppSettings: GetAppSettingsUseCase(fakeSettings),
        getUsers: GetUsersUseCase(fakeSettings),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(_FixedClock(fixedToday)),
            getHomeDashboardSummaryUseCaseProvider.overrideWith(
              (ref) async => fakeUseCase,
            ),
          ],
          child: MaterialApp.router(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enabled, but no actual low-stock products -> section completely hidden.
      expect(find.text('تنبيهات انخفاض المخزون'), findsNothing);
      expect(find.text('لا توجد تنبيهات انخفاض مخزون حالياً.'), findsNothing);

      // Add a low-stock item while enabled -> section appears.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      withLowStock = true;
      container.read(inventoryVersionProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.text('تنبيهات انخفاض المخزون'), findsOneWidget);
      expect(find.text('حليب مجفف'), findsOneWidget);

      // Disable low-stock alerts in settings -> section disappears even with low stock.
      enableLowStockAlerts = false;
      container.read(settingsVersionProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.text('تنبيهات انخفاض المخزون'), findsNothing);
      expect(find.text('حليب مجفف'), findsNothing);
    },
  );
}

class _DynamicStubInventoryRepo implements InventoryRepository {
  _DynamicStubInventoryRepo(this._withLowStock);

  final bool Function() _withLowStock;

  @override
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    dynamic tx,
  }) async {
    final low = _withLowStock();
    return <ProductStockSummary>[
      ProductStockSummary(
        productId: 1,
        productName: 'حليب مجفف',
        productType: ProductType.saleable,
        unitName: 'علبة',
        currentBalance: ScaledQuantity.fromInt(low ? 2 : 20),
        lowStockThreshold: ScaledQuantity.fromInt(5),
        hasOpeningBalance: true,
        isLowStock: low,
        isActive: true,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ToggleableSettingsRepo implements SettingsRepository {
  _ToggleableSettingsRepo(this._readEnabled, {this.readLowStockAlertsEnabled});

  final bool Function() _readEnabled;
  final bool Function()? readLowStockAlertsEnabled;

  @override
  Future<AppSettingsState> getAppSettings() async => AppSettingsState(
    activeUserId: 1,
    requireReceiptDocument: false,
    currency: 'YER',
    schemaVersion: 2,
    enableCentralWorkingDate: _readEnabled(),
    enableLowStockAlerts: readLowStockAlertsEnabled?.call() ?? true,
  );

  @override
  Future<List<LocalUser>> getUsers() async => const <LocalUser>[
    LocalUser(id: 1, displayName: 'المستخدم الرئيسي', isActive: true),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
