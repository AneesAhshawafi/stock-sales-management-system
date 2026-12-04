import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';

/// Standard RTL back navigation button for secondary `products_units` screens.
class ProductsUnitsBackButton extends StatelessWidget {
  const ProductsUnitsBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'رجوع',
      icon: const Icon(LucideIcons.arrowRight),
      onPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      },
    );
  }
}
