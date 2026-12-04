import 'package:flutter/material.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';

/// Typography tokens anchored on the offline bundled `Cairo` font family
/// (Regular 400, Medium 500, Bold 700) with tabular numeric figures.
abstract final class AppTypography {
  /// Offline bundled font family name registered in `pubspec.yaml`.
  static const String fontFamily = 'Cairo';

  /// Font feature list enforcing fixed-width aligned figures in tables and totals.
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static const TextStyle _base = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontFeatures: tabularFigures,
  );

  /// Prominent KPI / balance headline (`24sp`, Bold 700).
  static final TextStyle headlineMedium = _base.copyWith(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  /// Section or summary card heading (`20sp`, Bold 700).
  static final TextStyle headlineSmall = _base.copyWith(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  /// Screen / AppBar title (`18sp`, Bold 700).
  static final TextStyle titleLarge = _base.copyWith(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  /// Card title and secondary heading (`16sp`, Medium 500).
  static final TextStyle titleMedium = _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  /// Field label and list item title (`14sp`, Medium 500).
  static final TextStyle titleSmall = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  /// Primary body text (`16sp`, Regular 400).
  static final TextStyle bodyLarge = _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  /// Standard body text (`14sp`, Regular 400).
  static final TextStyle bodyMedium = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  /// Supporting caption or helper text (`12sp`, Regular 400).
  static final TextStyle bodySmall = _base.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
    height: 1.45,
  );

  /// Primary action button label (`15sp`, Bold 700).
  static final TextStyle labelLarge = _base.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  /// Semantic badge and navigation bar label (`12sp`, Medium 500).
  static final TextStyle labelMedium = _base.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
    height: 1.3,
  );

  /// Compact badge / unit suffix label (`11sp`, Medium 500).
  static final TextStyle labelSmall = _base.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
    height: 1.3,
  );

  /// Emphasized tabular figure style for cashbox balances and invoice totals.
  static final TextStyle numericLarge = headlineMedium.copyWith(
    fontWeight: FontWeight.w700,
    fontFeatures: tabularFigures,
  );

  /// Medium tabular figure style for card summaries and line totals.
  static final TextStyle numericMedium = titleLarge.copyWith(
    fontWeight: FontWeight.w700,
    fontFeatures: tabularFigures,
  );

  /// Standard tabular figure style for table cells and quantities.
  static final TextStyle numericBody = bodyMedium.copyWith(
    fontWeight: FontWeight.w500,
    fontFeatures: tabularFigures,
  );

  /// Applies [tabularFigures] to any [TextStyle].
  static TextStyle asTabular(TextStyle style) =>
      style.copyWith(fontFeatures: tabularFigures);

  /// Material 3 [TextTheme] configured with `Cairo` and clear readable weights.
  static TextTheme get textTheme => TextTheme(
    headlineMedium: headlineMedium,
    headlineSmall: headlineSmall,
    titleLarge: titleLarge,
    titleMedium: titleMedium,
    titleSmall: titleSmall,
    bodyLarge: bodyLarge,
    bodyMedium: bodyMedium,
    bodySmall: bodySmall,
    labelLarge: labelLarge,
    labelMedium: labelMedium,
    labelSmall: labelSmall,
  );
}
