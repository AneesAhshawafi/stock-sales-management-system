import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';

/// Standard RTL back button for `inventory` sub-screens that works both inside
/// `GoRouter` and standalone `Navigator` trees.
class InventoryBackButton extends StatelessWidget {
  const InventoryBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'رجوع',
      icon: const Icon(LucideIcons.arrowRight),
      onPressed: () {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
          return;
        }
        final router = GoRouter.maybeOf(context);
        if (router != null) {
          router.go(AppRoutes.stock);
        }
      },
    );
  }
}
