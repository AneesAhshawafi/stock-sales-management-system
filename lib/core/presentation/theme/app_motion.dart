import 'package:flutter/widgets.dart';

/// Moderate motion duration and easing tokens that honor reduced-motion
/// accessibility preferences via [MediaQuery.disableAnimationsOf].
abstract final class AppMotion {
  /// Standard page transition duration (`220ms`).
  static const Duration pageTransition = Duration(milliseconds: 220);

  /// Card appearance and reveal duration (`180ms`).
  static const Duration cardAppear = Duration(milliseconds: 180);

  /// Interactive feedback and state-change duration (`200ms`).
  static const Duration feedback = Duration(milliseconds: 200);

  /// Decelerated curve for route transitions.
  static const Curve pageCurve = Curves.easeOutCubic;

  /// Smooth easing curve for local UI state transitions.
  static const Curve standardCurve = Curves.easeOut;

  /// Returns whether animations are disabled in the nearest [MediaQuery].
  static bool isAnimationsDisabled(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// Resolves [duration] to [Duration.zero] when animations are disabled.
  static Duration resolveDuration(BuildContext context, Duration duration) =>
      isAnimationsDisabled(context) ? Duration.zero : duration;

  /// Resolves [pageTransition] for the given [context].
  static Duration pageTransitionOf(BuildContext context) =>
      resolveDuration(context, pageTransition);

  /// Resolves [cardAppear] for the given [context].
  static Duration cardAppearOf(BuildContext context) =>
      resolveDuration(context, cardAppear);

  /// Resolves [feedback] for the given [context].
  static Duration feedbackOf(BuildContext context) =>
      resolveDuration(context, feedback);
}
