import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/home_providers.dart';

import '../../domain/entities/home_dashboard_summary.dart';

Duration? _noRetry(int retryCount, Object error) => null;

final homeControllerProvider =
    AsyncNotifierProvider<HomeController, HomeDashboardSummary>(
      HomeController.new,
      retry: _noRetry,
    );

class HomeController extends AsyncNotifier<HomeDashboardSummary> {
  @override
  Future<HomeDashboardSummary> build() async {
    ref.watch(catalogVersionProvider);
    ref.watch(inventoryVersionProvider);
    ref.watch(cashboxVersionProvider);
    ref.watch(salesVersionProvider);
    ref.watch(settingsVersionProvider);
    final useCase = await ref.read(
      getHomeDashboardSummaryUseCaseProvider.future,
    );
    return useCase();
  }

  Future<void> refresh() async {
    state = const AsyncLoading<HomeDashboardSummary>();
    state = await AsyncValue.guard(() async {
      final useCase = await ref.read(
        getHomeDashboardSummaryUseCaseProvider.future,
      );
      return useCase();
    });
  }
}
