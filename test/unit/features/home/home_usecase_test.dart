import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/repositories/cashbox_repository.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_current_cash_balance_usecase.dart';
import 'package:stock_sales_management_system/features/home/domain/usecases/get_home_dashboard_summary_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_stock_summaries_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_app_settings_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_users_usecase.dart';

class _FakeCashboxRepository implements CashboxRepository {
  _FakeCashboxRepository(this.balance);
  final Money balance;

  @override
  Future<Money> getCurrentBalance({TransactionContext? tx}) async => balance;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeInventoryRepository implements InventoryRepository {
  _FakeInventoryRepository(this.summaries);
  final List<ProductStockSummary> summaries;

  @override
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    TransactionContext? tx,
  }) async => summaries;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSettingsRepository implements SettingsRepository {
  _FakeSettingsRepository(this.settings, this.users);
  final AppSettingsState settings;
  final List<LocalUser> users;

  @override
  Future<AppSettingsState> getAppSettings() async => settings;

  @override
  Future<List<LocalUser>> getUsers() async => users;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('GetHomeDashboardSummaryUseCase aggregates cash, products, low-stock alerts, active user, and backup time', () async {
    final backupAt = DateTime(2026, 12, 4, 8, 0);
    final useCase = GetHomeDashboardSummaryUseCase(
      getCurrentCashBalance: GetCurrentCashBalanceUseCase(
        _FakeCashboxRepository(const Money(45000)),
      ),
      getStockSummaries: GetStockSummariesUseCase(
        _FakeInventoryRepository(<ProductStockSummary>[
          ProductStockSummary(
            productId: 1,
            productName: 'سكر',
            productType: ProductType.saleable,
            unitName: 'كيس',
            currentBalance: ScaledQuantity.fromInt(2),
            lowStockThreshold: ScaledQuantity.fromInt(5),
            hasOpeningBalance: true,
            isLowStock: true,
            isActive: true,
          ),
          ProductStockSummary(
            productId: 2,
            productName: 'أرز',
            productType: ProductType.saleable,
            unitName: 'كيس',
            currentBalance: ScaledQuantity.fromInt(20),
            lowStockThreshold: ScaledQuantity.fromInt(5),
            hasOpeningBalance: true,
            isLowStock: false,
            isActive: true,
          ),
        ]),
      ),
      getAppSettings: GetAppSettingsUseCase(
        _FakeSettingsRepository(
          AppSettingsState(
            activeUserId: 2,
            requireReceiptDocument: false,
            currency: 'YER',
            schemaVersion: 1,
            lastBackupAt: backupAt,
          ),
          const <LocalUser>[
            LocalUser(id: 1, displayName: 'المستخدم الرئيسي', isActive: true),
            LocalUser(id: 2, displayName: 'فاطمة', isActive: true),
          ],
        ),
      ),
      getUsers: GetUsersUseCase(
        _FakeSettingsRepository(
          const AppSettingsState(
            activeUserId: 2,
            requireReceiptDocument: false,
            currency: 'YER',
            schemaVersion: 1,
          ),
          const <LocalUser>[
            LocalUser(id: 1, displayName: 'المستخدم الرئيسي', isActive: true),
            LocalUser(id: 2, displayName: 'فاطمة', isActive: true),
          ],
        ),
      ),
    );

    final summary = await useCase();

    expect(summary.cashBalance, const Money(45000));
    expect(summary.activeProductsCount, 2);
    expect(summary.lowStockAlerts.length, 1);
    expect(summary.lowStockAlerts.single.productName, 'سكر');
    expect(summary.enableLowStockAlerts, isTrue);
    expect(summary.activeUserDisplayName, 'فاطمة');
    expect(summary.lastBackupAt, backupAt);
  });

  test('GetHomeDashboardSummaryUseCase suppresses low-stock alerts when disabled in settings', () async {
    final disabledSettingsRepo = _FakeSettingsRepository(
      const AppSettingsState(
        activeUserId: 1,
        requireReceiptDocument: false,
        currency: 'YER',
        schemaVersion: 2,
        enableLowStockAlerts: false,
      ),
      const <LocalUser>[
        LocalUser(id: 1, displayName: 'المستخدم الرئيسي', isActive: true),
      ],
    );
    final useCase = GetHomeDashboardSummaryUseCase(
      getCurrentCashBalance: GetCurrentCashBalanceUseCase(
        _FakeCashboxRepository(const Money(1000)),
      ),
      getStockSummaries: GetStockSummariesUseCase(
        _FakeInventoryRepository(<ProductStockSummary>[
          ProductStockSummary(
            productId: 1,
            productName: 'سكر',
            productType: ProductType.saleable,
            unitName: 'كيس',
            currentBalance: ScaledQuantity.fromInt(2),
            lowStockThreshold: ScaledQuantity.fromInt(5),
            hasOpeningBalance: true,
            isLowStock: true,
            isActive: true,
          ),
        ]),
      ),
      getAppSettings: GetAppSettingsUseCase(disabledSettingsRepo),
      getUsers: GetUsersUseCase(disabledSettingsRepo),
    );

    final summary = await useCase();

    expect(summary.enableLowStockAlerts, isFalse);
    expect(summary.lowStockAlerts, isEmpty);
  });
}
