import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';

import 'app_drawer.dart';

/// Persistent bottom-navigation shell hosting the 5 primary sections and the
/// side [AppDrawer].
class AppShellScaffold extends StatelessWidget {
  const AppShellScaffold({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  /// Opens the shell's side [AppDrawer] from any nested tab screen.
  static void openDrawer(BuildContext context) {
    context
        .findAncestorStateOfType<_AppShellScaffoldState>()
        ?.openShellDrawer();
  }

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return _AppShellScaffoldScope(
      navigationShell: navigationShell,
      onDestinationSelected: _onDestinationSelected,
    );
  }
}

class _AppShellScaffoldScope extends StatefulWidget {
  const _AppShellScaffoldScope({
    required this.navigationShell,
    required this.onDestinationSelected,
  });

  final StatefulNavigationShell navigationShell;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<_AppShellScaffoldScope> createState() => _AppShellScaffoldState();
}

class _AppShellScaffoldState extends State<_AppShellScaffoldScope> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  void openShellDrawer() {
    _scaffoldKey.currentState?.openDrawer();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: const AppDrawer(),
      body: widget.navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: widget.navigationShell.currentIndex,
          onDestinationSelected: widget.onDestinationSelected,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: <NavigationDestination>[
            for (final tab in AppRoutes.primaryTabs)
              NavigationDestination(
                icon: Icon(tab.icon),
                selectedIcon: Icon(tab.icon, color: AppColors.primary),
                label: tab.label,
              ),
          ],
        ),
      ),
    );
  }
}
