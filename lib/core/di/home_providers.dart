import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/home/domain/usecases/get_home_dashboard_summary_usecase.dart';
import 'cashbox_providers.dart';
import 'inventory_providers.dart';
import 'settings_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides [GetHomeDashboardSummaryUseCase].
final getHomeDashboardSummaryUseCaseProvider =
    FutureProvider<GetHomeDashboardSummaryUseCase>((ref) async {
      final getCashBalance = await ref.watch(
        getCurrentCashBalanceUseCaseProvider.future,
      );
      final getStockSummaries = await ref.watch(
        getStockSummariesUseCaseProvider.future,
      );
      final getAppSettings = await ref.watch(
        getAppSettingsUseCaseProvider.future,
      );
      final getUsers = await ref.watch(getUsersUseCaseProvider.future);

      return GetHomeDashboardSummaryUseCase(
        getCurrentCashBalance: getCashBalance,
        getStockSummaries: getStockSummaries,
        getAppSettings: getAppSettings,
        getUsers: getUsers,
      );
    }, retry: _noRetry);
