import 'package:flutter/material.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_motion.dart';

/// Animated state switcher that collapses its transition duration to
/// [Duration.zero] when [MediaQuery.disableAnimationsOf] is true.
class MotionStateSwitcher extends StatelessWidget {
  const MotionStateSwitcher({
    required this.child,
    super.key,
    this.duration,
    this.switchInCurve = AppMotion.standardCurve,
    this.switchOutCurve = AppMotion.standardCurve,
    this.transitionBuilder = AnimatedSwitcher.defaultTransitionBuilder,
  });

  final Widget child;
  final Duration? duration;
  final Curve switchInCurve;
  final Curve switchOutCurve;
  final AnimatedSwitcherTransitionBuilder transitionBuilder;

  @override
  Widget build(BuildContext context) {
    final resolvedDuration = AppMotion.resolveDuration(
      context,
      duration ?? AppMotion.feedback,
    );

    return AnimatedSwitcher(
      duration: resolvedDuration,
      reverseDuration: resolvedDuration,
      switchInCurve: switchInCurve,
      switchOutCurve: switchOutCurve,
      transitionBuilder: transitionBuilder,
      child: child,
    );
  }
}
