import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/router/app_router.dart';

/// Root application widget configuring [ProviderScope], Arabic RTL
/// localization, Material 3 light [AppTheme.light], and [GoRouter].
class StockSalesApp extends StatelessWidget {
  const StockSalesApp({super.key, this.router});

  /// Optional router override for isolated widget tests.
  final GoRouter? router;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(child: _StockSalesAppView(router: router));
  }
}

class _StockSalesAppView extends ConsumerWidget {
  const _StockSalesAppView({this.router});

  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeRouter = router ?? ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'نظام إدارة المخزون والمبيعات',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      routerConfig: activeRouter,
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
