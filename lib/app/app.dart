import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/router/app_router.dart';
import 'package:stock_sales_management_system/features/settings/presentation/screens/welcome_onboarding_screen.dart';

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
    final onboardingAsync = router != null
        ? const AsyncData<bool>(true)
        : ref.watch(onboardingCompletedProvider);

    // Show the first-launch welcome screen only when onboarding_completed == false.
    // Falls back to the main router on DB-less widget smoke tests (AsyncError).
    final showWelcome = onboardingAsync.value == false;

    if (showWelcome) {
      return MaterialApp(
        title: 'مِداد المحاسبي',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light,
        home: const WelcomeOnboardingScreen(),
        builder: (context, child) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          );
        },
      );
    }

    return MaterialApp.router(
      title: 'مِداد المحاسبي',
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
