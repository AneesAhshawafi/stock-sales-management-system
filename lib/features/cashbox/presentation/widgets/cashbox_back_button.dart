import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../cashbox_routes.dart';

/// Standard RTL back navigation button for secondary `cashbox` screens.
class CashboxBackButton extends StatelessWidget {
  const CashboxBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'رجوع',
      icon: const Icon(LucideIcons.arrowRight),
      onPressed: () {
        final router = GoRouter.maybeOf(context);
        if (router != null) {
          if (router.canPop()) {
            router.pop();
          } else {
            router.go(CashboxRoutes.cashbox);
          }
          return;
        }
        Navigator.of(context).maybePop();
      },
    );
  }
}

/// Navigates to a cashbox secondary route using [GoRouter] when available,
/// falling back cleanly to [Navigator] for isolated widget tests.
Future<T?> pushCashboxScreen<T>(
  BuildContext context, {
  required String routePath,
  required WidgetBuilder fallbackBuilder,
}) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    return router.push<T>(routePath);
  }
  return Navigator.of(context)
      .push<T>(MaterialPageRoute<T>(builder: fallbackBuilder));
}

/// Pops the current cashbox form screen with an optional [result].
void popCashboxScreen<T>(BuildContext context, [T? result]) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    if (router.canPop()) {
      router.pop<T>(result);
    } else {
      router.go(CashboxRoutes.cashbox);
    }
    return;
  }
  Navigator.of(context).pop<T>(result);
}
