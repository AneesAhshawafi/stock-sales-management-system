import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_current_cash_balance_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_stock_summaries_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_app_settings_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_users_usecase.dart';

import '../entities/home_dashboard_summary.dart';

/// Aggregates current cashbox balance, active product count, low-stock alerts,
/// active user display name, and last backup timestamp for [HomeScreen].
class GetHomeDashboardSummaryUseCase {
  const GetHomeDashboardSummaryUseCase({
    required this._getCurrentCashBalance,
    required this._getStockSummaries,
    required this._getAppSettings,
    required this._getUsers,
  });

  final GetCurrentCashBalanceUseCase _getCurrentCashBalance;
  final GetStockSummariesUseCase _getStockSummaries;
  final GetAppSettingsUseCase _getAppSettings;
  final GetUsersUseCase _getUsers;

  Future<HomeDashboardSummary> call() async {
    final cashBalanceFuture = _getCurrentCashBalance();
    final stockSummariesFuture = _getStockSummaries(activeOnly: true);
    final settingsFuture = _getAppSettings();
    final usersFuture = _getUsers();

    final cashBalance = await cashBalanceFuture;
    final stockSummaries = await stockSummariesFuture;
    final settings = await settingsFuture;
    final users = await usersFuture;

    final lowStockAlerts = settings.enableLowStockAlerts
        ? stockSummaries
              .where((item) => item.isLowStock)
              .toList(growable: false)
        : const <ProductStockSummary>[];

    var activeUserDisplayName = LocalUser.defaultPrimaryDisplayName;
    for (final user in users) {
      if (user.id == settings.activeUserId) {
        activeUserDisplayName = user.displayName;
        break;
      }
    }

    return HomeDashboardSummary(
      cashBalance: cashBalance,
      activeProductsCount: stockSummaries.length,
      lowStockAlerts: lowStockAlerts,
      activeUserDisplayName: activeUserDisplayName,
      lastBackupAt: settings.lastBackupAt,
      enableCentralWorkingDate: settings.enableCentralWorkingDate,
      enableLowStockAlerts: settings.enableLowStockAlerts,
    );
  }
}
