import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:stock_sales_management_system/core/presentation/shell/app_shell_scaffold.dart';
import 'package:stock_sales_management_system/core/presentation/shell/shell_placeholder_screens.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_motion.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';
import 'package:stock_sales_management_system/features/backup_restore/presentation/screens/backup_restore_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/cashbox_routes.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/bank_deposit_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cash_expense_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cash_opening_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cash_transaction_details_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cashbox_screen.dart';
import 'package:stock_sales_management_system/features/home/presentation/screens/home_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/inventory_routes.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_issue_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_ledger_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_movement_details_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_opening_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_receipt_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_transfer_screen.dart';
import 'package:stock_sales_management_system/features/products_units/presentation/products_units_routes.dart';
import 'package:stock_sales_management_system/features/products_units/presentation/screens/product_form_screen.dart';
import 'package:stock_sales_management_system/features/products_units/presentation/screens/products_list_screen.dart';
import 'package:stock_sales_management_system/features/products_units/presentation/screens/units_screen.dart';
import 'package:stock_sales_management_system/features/about/presentation/screens/about_app_screen.dart';
import 'package:stock_sales_management_system/features/about/presentation/screens/about_developer_screen.dart';
import 'package:stock_sales_management_system/features/reports/presentation/screens/reports_screen.dart';
import 'package:stock_sales_management_system/features/sales/presentation/sales_routes.dart';
import 'package:stock_sales_management_system/features/sales/presentation/screens/create_sale_screen.dart';
import 'package:stock_sales_management_system/features/sales/presentation/screens/sale_details_screen.dart';
import 'package:stock_sales_management_system/features/sales/presentation/screens/sales_list_screen.dart';
import 'package:stock_sales_management_system/features/settings/presentation/screens/settings_screen.dart';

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
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: HomeScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.sales,
                name: AppRoutes.salesName,
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: SalesListScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.stock,
                name: AppRoutes.stockName,
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: InventoryScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.cashbox,
                name: AppRoutes.cashboxName,
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: CashboxScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.reports,
                name: AppRoutes.reportsName,
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: ReportsScreen()),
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
          child: const ProductsListScreen(),
        ),
      ),
      GoRoute(
        path: ProductsUnitsRoutes.newProduct,
        name: ProductsUnitsRoutes.newProductName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const ProductFormScreen(),
        ),
      ),
      GoRoute(
        path: ProductsUnitsRoutes.editProductPattern,
        name: ProductsUnitsRoutes.editProductName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final parsedId = int.tryParse(state.pathParameters['id'] ?? '') ?? -1;
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: ProductFormScreen(productId: parsedId),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.units,
        name: AppRoutes.unitsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const UnitsScreen(),
        ),
      ),
      GoRoute(
        path: InventoryRoutes.stockOpening,
        name: InventoryRoutes.stockOpeningName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: StockOpeningScreen(editMovementId: editId),
          );
        },
      ),
      GoRoute(
        path: InventoryRoutes.stockReceipt,
        name: InventoryRoutes.stockReceiptName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: StockReceiptScreen(editMovementId: editId),
          );
        },
      ),
      GoRoute(
        path: InventoryRoutes.stockIssue,
        name: InventoryRoutes.stockIssueName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: StockIssueScreen(editMovementId: editId),
          );
        },
      ),
      GoRoute(
        path: InventoryRoutes.stockTransfer,
        name: InventoryRoutes.stockTransferName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: StockTransferScreen(editMovementId: editId),
          );
        },
      ),
      GoRoute(
        path: InventoryRoutes.stockLedger,
        name: InventoryRoutes.stockLedgerName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final warehouseId = int.tryParse(
            state.uri.queryParameters['warehouseId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: StockLedgerScreen(initialWarehouseId: warehouseId),
          );
        },
      ),
      GoRoute(
        path: InventoryRoutes.stockMovementDetailsPattern,
        name: InventoryRoutes.stockMovementDetailsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final parsedId = int.tryParse(state.pathParameters['id'] ?? '') ?? -1;
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: StockMovementDetailsScreen(movementId: parsedId),
          );
        },
      ),
      GoRoute(
        path: CashboxRoutes.opening,
        name: CashboxRoutes.openingName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: CashOpeningScreen(editTransactionId: editId),
          );
        },
      ),
      GoRoute(
        path: CashboxRoutes.newExpense,
        name: CashboxRoutes.newExpenseName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: CashExpenseScreen(editTransactionId: editId),
          );
        },
      ),
      GoRoute(
        path: CashboxRoutes.newBankDeposit,
        name: CashboxRoutes.newBankDepositName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: BankDepositScreen(editTransactionId: editId),
          );
        },
      ),
      GoRoute(
        path: CashboxRoutes.transactionDetailsPattern,
        name: CashboxRoutes.transactionDetailsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final parsedId = int.tryParse(state.pathParameters['id'] ?? '') ?? -1;
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: CashTransactionDetailsScreen(transactionId: parsedId),
          );
        },
      ),
      GoRoute(
        path: SalesRoutes.newSale,
        name: SalesRoutes.newSaleName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final editId = int.tryParse(
            state.uri.queryParameters['editId'] ?? '',
          );
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: CreateSaleScreen(editSaleId: editId),
          );
        },
      ),
      GoRoute(
        path: SalesRoutes.saleDetails,
        name: SalesRoutes.saleDetailsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final parsedId = int.tryParse(state.pathParameters['id'] ?? '') ?? -1;
          return buildRtlTransitionPage<void>(
            context: context,
            key: state.pageKey,
            name: state.name,
            child: SaleDetailsScreen(saleId: parsedId),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.settings,
        name: AppRoutes.settingsName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: SettingsScreen(
            onOpenBackupRestore: () => context.push(AppRoutes.backupRestore),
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
          child: const BackupRestoreScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.aboutApp,
        name: AppRoutes.aboutAppName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const AboutAppScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.aboutDeveloper,
        name: AppRoutes.aboutDeveloperName,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => buildRtlTransitionPage<void>(
          context: context,
          key: state.pageKey,
          name: state.name,
          child: const AboutDeveloperScreen(),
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
