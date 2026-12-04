import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Descriptor for a primary bottom-navigation destination.
class AppNavTab {
  const AppNavTab({
    required this.path,
    required this.name,
    required this.label,
    required this.icon,
  });

  final String path;
  final String name;
  final String label;
  final IconData icon;
}

/// Centralized route paths, route names, and primary navigation tab metadata.
abstract final class AppRoutes {
  // Primary bottom navigation tab paths.
  static const String home = '/';
  static const String sales = '/sales';
  static const String stock = '/stock';
  static const String cashbox = '/cashbox';
  static const String reports = '/reports';

  // Secondary route paths.
  static const String more = '/more';
  static const String products = '/products';
  static const String units = '/units';
  static const String settings = '/settings';
  static const String backupRestore = '/backup-restore';
  static const String aboutApp = '/about-app';
  static const String aboutDeveloper = '/about-developer';

  // Route names.
  static const String homeName = 'home';
  static const String salesName = 'sales';
  static const String stockName = 'stock';
  static const String cashboxName = 'cashbox';
  static const String reportsName = 'reports';
  static const String moreName = 'more';
  static const String productsName = 'products';
  static const String unitsName = 'units';
  static const String settingsName = 'settings';
  static const String backupRestoreName = 'backup-restore';
  static const String aboutAppName = 'about-app';
  static const String aboutDeveloperName = 'about-developer';

  /// Ordered 5 bottom navigation destinations from `ui_ux_specification.md` §2.
  static const List<AppNavTab> primaryTabs = <AppNavTab>[
    AppNavTab(
      path: home,
      name: homeName,
      label: 'الرئيسية',
      icon: LucideIcons.layoutDashboard,
    ),
    AppNavTab(
      path: sales,
      name: salesName,
      label: 'المبيعات',
      icon: LucideIcons.shoppingCart,
    ),
    AppNavTab(
      path: stock,
      name: stockName,
      label: 'المخزون',
      icon: LucideIcons.boxes,
    ),
    AppNavTab(
      path: cashbox,
      name: cashboxName,
      label: 'الخزنة',
      icon: LucideIcons.wallet,
    ),
    AppNavTab(
      path: reports,
      name: reportsName,
      label: 'التقارير',
      icon: LucideIcons.chartColumn,
    ),
  ];
}
