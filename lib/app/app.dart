import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/router/app_router.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';
import 'package:stock_sales_management_system/features/documents/presentation/services/pending_camera_recovery_store.dart';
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

class _StockSalesAppView extends ConsumerStatefulWidget {
  const _StockSalesAppView({this.router});

  final GoRouter? router;

  @override
  ConsumerState<_StockSalesAppView> createState() => _StockSalesAppViewState();
}

class _StockSalesAppViewState extends ConsumerState<_StockSalesAppView> {
  @override
  void initState() {
    super.initState();
    if (widget.router == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _recoverLostCameraCaptureIfNeeded();
      });
    }
  }

  Future<void> _recoverLostCameraCaptureIfNeeded() async {
    try {
      final lostMedia = await ref
          .read(documentMediaPickerProvider)
          .retrieveLostDocument();
      final pending = await PendingCameraRecoveryStore.consumeIfFresh();
      if (!mounted || pending == null) return;

      if (lostMedia != null) {
        ref
            .read(recoveredCameraCaptureProvider.notifier)
            .setCapture(
              RecoveredCameraCapture(
                documentType: pending.documentType,
                media: lostMedia,
              ),
            );
      }

      if (pending.route != AppRoutes.home) {
        ref.read(appRouterProvider).push(pending.route);
      }
    } catch (_) {
      // Never break app startup if recovery fails.
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeRouter = widget.router ?? ref.watch(appRouterProvider);
    final onboardingAsync = widget.router != null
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
