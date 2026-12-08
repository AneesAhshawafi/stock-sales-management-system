import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/warehouses_repository.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';
import 'package:stock_sales_management_system/features/settings/presentation/screens/settings_screen.dart';

class _InMemoryWarehousesRepository implements WarehousesRepository {
  final Map<int, Warehouse> warehouses = <int, Warehouse>{
    1: Warehouse(
      id: 1,
      name: 'المخزن الرئيسي',
      isDefault: true,
      isActive: true,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    ),
  };
  int _nextId = 2;

  @override
  Future<Warehouse> createWarehouse({
    required String name,
    required DateTime createdAt,
    TransactionContext? tx,
  }) async {
    final w = Warehouse(
      id: _nextId++,
      name: name,
      isDefault: false,
      isActive: true,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
    warehouses[w.id] = w;
    return w;
  }

  @override
  Future<Warehouse?> getWarehouseById(int id, {TransactionContext? tx}) async =>
      warehouses[id];

  @override
  Future<List<Warehouse>> getWarehouses({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    return warehouses.values
        .where((w) => isActive == null || w.isActive == isActive)
        .toList();
  }

  @override
  Future<Warehouse> renameWarehouse({
    required int id,
    required String name,
    required DateTime updatedAt,
    TransactionContext? tx,
  }) async {
    final existing = warehouses[id];
    if (existing == null) throw const NotFoundFailure();
    final updated = existing.copyWith(name: name, updatedAt: updatedAt);
    warehouses[id] = updated;
    return updated;
  }
}

class _InMemorySettingsRepository implements SettingsRepository {
  _InMemorySettingsRepository(this._warehousesRepo);

  final _InMemoryWarehousesRepository _warehousesRepo;
  final Map<int, LocalUser> users = <int, LocalUser>{
    1: const LocalUser(
      id: 1,
      displayName: LocalUser.defaultPrimaryDisplayName,
      isActive: true,
    ),
  };
  int _nextId = 2;
  AppSettingsState settings = const AppSettingsState(
    activeUserId: 1,
    requireReceiptDocument: false,
    currency: 'YER',
    schemaVersion: 1,
  );

  @override
  Future<LocalUser> createUser(String displayName) async {
    final user = LocalUser(
      id: _nextId++,
      displayName: displayName,
      isActive: true,
    );
    users[user.id] = user;
    return user;
  }

  @override
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  }) async {
    final existing = users[userId]!;
    final updated = existing.copyWith(displayName: displayName);
    users[userId] = updated;
    return updated;
  }

  @override
  Future<void> deleteUser(int userId) async {
    users.remove(userId);
  }

  @override
  Future<AppSettingsState> getAppSettings() async => settings;

  @override
  Future<LocalUser?> getUserById(int userId) async => users[userId];

  @override
  Future<List<LocalUser>> getUsers() async => users.values.toList();

  @override
  Future<bool> hasLedgerReferences(int userId) async => false;

  @override
  Future<void> setActiveUserId(int userId) async {
    settings = settings.copyWith(activeUserId: userId);
  }

  @override
  Future<void> setRequireReceiptDocument(bool required) async {
    settings = settings.copyWith(requireReceiptDocument: required);
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    settings = settings.copyWith(onboardingCompleted: completed);
  }

  @override
  Future<bool> isActiveWarehouseExists(int warehouseId) async {
    final w = _warehousesRepo.warehouses[warehouseId];
    return w != null && w.isActive;
  }

  @override
  Future<void> setSalesWarehouseId(int warehouseId) async {
    settings = settings.copyWith(salesWarehouseId: warehouseId);
  }

  @override
  Future<void> setEnableCentralWorkingDate(bool enabled) async {
    settings = settings.copyWith(enableCentralWorkingDate: enabled);
  }

  @override
  Future<void> setEnableOperationDateReminder(bool enabled) async {
    settings = settings.copyWith(enableOperationDateReminder: enabled);
  }

  @override
  Future<void> setEnableLowStockAlerts(bool enabled) async {
    settings = settings.copyWith(enableLowStockAlerts: enabled);
  }

  @override
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  }) async {
    final updated = users[userId]!.copyWith(isActive: isActive);
    users[userId] = updated;
    return updated;
  }
}

Widget _buildTestApp({
  required SettingsRepository repository,
  required WarehousesRepository warehousesRepository,
  VoidCallback? onOpenBackupRestore,
}) {
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(AsyncData(repository)),
      warehousesRepositoryProvider.overrideWithValue(
        AsyncData(warehousesRepository),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: SettingsScreen(onOpenBackupRestore: onOpenBackupRestore),
    ),
  );
}

void main() {
  testWidgets(
    'displays users and warehouses, manages sales warehouse and working date toggles',
    (tester) async {
      final warehousesRepo = _InMemoryWarehousesRepository();
      final repo = _InMemorySettingsRepository(warehousesRepo);
      await tester.pumpWidget(
        _buildTestApp(repository: repo, warehousesRepository: warehousesRepo),
      );
      await tester.pumpAndSettle();

      expect(find.text(LocalUser.defaultPrimaryDisplayName), findsOneWidget);
      expect(find.text('المخزن الرئيسي'), findsOneWidget);
      expect(find.text('مخزن المبيعات'), findsOneWidget);

      // Trying to disable the currently active user shows an Arabic error.
      await tester.tap(find.text('تعطيل').first);
      await tester.pumpAndSettle();
      expect(find.text('لا يمكن تعطيل المستخدم النشط حالياً.'), findsOneWidget);

      // Add a new user.
      await tester.enterText(find.byType(TextFormField).first, 'أمين المخزن');
      await tester.tap(find.text('إضافة مستخدم'));
      await tester.pumpAndSettle();
      expect(find.text('أمين المخزن'), findsOneWidget);

      // Rename the newly added user cleanly without controller disposal errors.
      await tester.tap(find.byTooltip('تعديل الاسم').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'محاسب المبيعات',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('محاسب المبيعات'), findsOneWidget);

      // Scroll to warehouses section, create a second warehouse, rename it, and select it for Sales.
      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('إضافة مخزن'),
        250,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, 'مخزن الفرع');
      await tester.tap(find.text('إضافة مخزن'));
      await tester.pumpAndSettle();
      expect(find.text('مخزن الفرع'), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('تعديل اسم المخزن').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('تعديل اسم المخزن').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'مخزن وسط المدينة',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('مخزن وسط المدينة'), findsOneWidget);

      await tester.ensureVisible(
        find.byTooltip('ربط قسم المبيعات بهذا المخزن').last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('ربط قسم المبيعات بهذا المخزن').last);
      await tester.pumpAndSettle();
      expect(repo.settings.salesWarehouseId, 2);

      // Scroll to switches and verify all 3 toggles.
      await tester.scrollUntilVisible(
        find.text('تذكير تغيير التاريخ عند العمليات'),
        250,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
          .hideCurrentSnackBar();
      await tester.pumpAndSettle();

      final switches = find.byType(Switch);
      expect(switches, findsNWidgets(4));

      expect(tester.widget<Switch>(switches.at(0)).value, isFalse);
      await tester.tap(switches.at(0));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(switches.at(0)).value, isTrue);
      expect(repo.settings.requireReceiptDocument, isTrue);

      expect(tester.widget<Switch>(switches.at(1)).value, isTrue);
      await tester.tap(switches.at(1));
      await tester.pumpAndSettle();
      expect(repo.settings.enableCentralWorkingDate, isFalse);

      expect(tester.widget<Switch>(switches.at(2)).value, isTrue);
      await tester.tap(switches.at(2));
      await tester.pumpAndSettle();
      expect(repo.settings.enableOperationDateReminder, isFalse);

      await tester.scrollUntilVisible(
        find.text('تنبيهات انخفاض المخزون'),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(switches.at(3)).value, isTrue);
      await tester.tap(switches.at(3));
      await tester.pumpAndSettle();
      expect(repo.settings.enableLowStockAlerts, isFalse);

      // Scroll to system info card at bottom.
      await tester.scrollUntilVisible(
        find.text('ريال يمني (ر.ي)'),
        250,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('ريال يمني (ر.ي)'), findsOneWidget);
      expect(find.text('v1'), findsOneWidget);
    },
  );
}
