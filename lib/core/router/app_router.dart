import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/shell/app_shell_scaffold.dart';
import 'package:stock_sales_management_system/core/presentation/shell/shell_placeholder_screens.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_motion.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';

/// Builds a calm RTL-aware transition page whose duration collapses to
/// [Duration.zero] when [MediaQuery.disableAnimationsOf] is true.
CustomTransitionPage<T> buildRtlTransitionPage<T>({
  required BuildContext context,
  required LocalKey key,
  required Widget child,
  String? name,
}) {
  final duration = AppMotion.pageTransitionOf(context);
  return CustomTransitionPage<T>(
    key: key,
    name: name,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (AppMotion.isAnimationsDisabled(context) ||
          duration == Duration.zero) {
        return child;
      }

      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.pageCurve,
        reverseCurve: AppMotion.standardCurve,
      );
      final slideOffset = Tween<Offset>(
        begin: const Offset(0.06, 0.0),
        end: Offset.zero,
      ).animate(curved);

      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: slideOffset,
          textDirection: Directionality.maybeOf(context) ?? TextDirection.rtl,
          child: child,
        ),
      );
    },
  );
}

/// Creates the application [GoRouter] with the 5-tab navigation shell and
/// secondary routes.
GoRouter createAppRouter({
  String initialLocation = AppRoutes.home,
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  final rootNavigatorKey =
      navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShellScaffold(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.home,
                name: AppRoutes.homeName,
                pageBuilder: (context, state) => const NoTransitionPage<void>(
                  child: HomePlaceholderScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.sales,
                name: AppRoutes.salesName,
                pageBuilder: (context, state) => const NoTransitionPage<void>(
                  child: TabPlaceholderScreen(
                    title: 'المبيعات',
                    icon: LucideIcons.shoppingCart,
                    description:
                        'ستعرض هذه الشاشة الفواتير وإنشاء مبيعات جديدة.',
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.stock,
                name: AppRoutes.stockName,
                pageBuilder: (context, state) => const NoTransitionPage<void>(
                  child: TabPlaceholderScreen(
                    title: 'المخزون',
                    icon: LucideIcons.boxes,
                    description: 'ستعرض هذه الشاشة أرصدة المخزون وحركات التوريد والتصريف.',
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.cashbox,
                name: AppRoutes.cashboxName,
                pageBuilder: (context, state) => const NoTransitionPage<void>(
                  child: TabPlaceholderScreen(
                    title: 'الخزنة',
                    icon: LucideIcons.wallet,
                    description: 'ستعرض هذه الشاشة رصيد الخزنة والمصروفات والإيداعات البنكية.',
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.reports,
                name: AppRoutes.reportsName,
                pageBuilder: (context, state) => const NoTransitionPage<void>(
                  child: TabPlaceholderScreen(
                    title: 'التقارير',
                    icon: LucideIcons.chartColumn,
                    description: 'ستعرض هذه الشاشة التقارير المالية وتقارير حركة المخزون وتصدير PDF.',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.more,
        name: AppRoutes.moreName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const MorePlaceholderScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.products,
        name: AppRoutes.productsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const SecondaryPlaceholderScreen(
            title: 'المنتجات',
            icon: LucideIcons.package,
            description:
                'ستُدار هنا البضائع القابلة للبيع والمستلزمات الاستهلاكية.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.units,
        name: AppRoutes.unitsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const SecondaryPlaceholderScreen(
            title: 'وحدات القياس',
            icon: LucideIcons.ruler,
            description: 'ستُدار هنا وحدات القياس المعتمدة للمنتجات.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.settings,
        name: AppRoutes.settingsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const SecondaryPlaceholderScreen(
            title: 'الإعدادات',
            icon: LucideIcons.settings,
            description: 'ستتوفر هنا إدارة المستخدم المحلي وإعدادات التطبيق.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.backupRestore,
        name: AppRoutes.backupRestoreName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const SecondaryPlaceholderScreen(
            title: 'النسخ الاحتياطي والاستعادة',
            icon: LucideIcons.databaseBackup,
            description: 'ستتوفر هنا أدوات النسخ الاحتياطي المشمول بالصور والاستعادة الآمنة.',
          ),
        ),
      ),
    ],
  );
}

/// Provides the root [GoRouter] instance and disposes it when the scope ends.
final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((ref) {
  final router = createAppRouter();
  ref.onDispose(router.dispose);
  return router;
});
