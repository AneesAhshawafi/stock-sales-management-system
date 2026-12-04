import 'package:flutter/material.dart';

/// 4px grid spacing, border radius, and touch-target constants.
abstract final class AppSpacing {
  /// Extra small spacing (`4px`).
  static const double xs = 4.0;

  /// Small spacing (`8px`).
  static const double sm = 8.0;

  /// Medium spacing (`12px`).
  static const double md = 12.0;

  /// Large spacing (`16px`), standard card and page padding.
  static const double lg = 16.0;

  /// Extra large spacing (`24px`).
  static const double xl = 24.0;

  /// Standard card corner radius (`12px`).
  static const double cardRadius = 12.0;

  /// Large card/dialog corner radius (`16px`).
  static const double cardRadiusLarge = 16.0;

  /// Standard input and button corner radius (`12px`).
  static const double controlRadius = 12.0;

  /// Semantic badge pill corner radius (`999px`).
  static const double pillRadius = 999.0;

  /// Minimum interactive touch target height (`48px`).
  static const double minTouchTarget = 48.0;

  /// Standard page horizontal/vertical inset padding.
  static const EdgeInsets pagePadding = EdgeInsets.all(lg);

  /// Standard internal padding for [AppCard].
  static const EdgeInsets cardPadding = EdgeInsets.all(lg);
}
