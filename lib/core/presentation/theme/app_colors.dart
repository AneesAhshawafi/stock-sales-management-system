import 'package:flutter/material.dart';

/// Semantic and surface color palette defined in `docs/visual_identity_guide.md`.
///
/// Colors are strictly semantic and flat — avoid gradients and decorative tints.
abstract final class AppColors {
  /// Primary brand and interactive action color (`#2563EB`).
  static const Color primary = Color(0xFF2563EB);

  /// Secondary / stock-in / cash-in / success color (`#0F766E`).
  static const Color secondary = Color(0xFF0F766E);

  /// Semantic alias for incoming stock/cash and success states.
  static const Color success = secondary;

  /// Semantic alias for incoming stock and cash flows.
  static const Color incoming = secondary;

  /// Warning and low-stock alert color (`#D97706`).
  static const Color warning = Color(0xFFD97706);

  /// Error, stock-out, cash-out, and destructive action color (`#DC2626`).
  static const Color error = Color(0xFFDC2626);

  /// Semantic alias for danger/destructive actions.
  static const Color danger = error;

  /// Semantic alias for outgoing stock and cash flows.
  static const Color outgoing = error;

  /// Scaffold and page background color (`#F8FAFC`).
  static const Color background = Color(0xFFF8FAFC);

  /// Flat card and elevated surface background (`#FFFFFF`).
  static const Color card = Color(0xFFFFFFFF);

  /// Surface alias matching [card].
  static const Color surface = card;

  /// Primary high-contrast body and heading text (`#1E293B`).
  static const Color textPrimary = Color(0xFF1E293B);

  /// Secondary labels, hints, and metadata text (`#64748B`).
  static const Color textSecondary = Color(0xFF64748B);

  /// Subtle 1px divider and card border color (`#E2E8F0`).
  static const Color border = Color(0xFFE2E8F0);

  /// Text/icon color rendered on top of [primary].
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// Text/icon color rendered on top of [secondary].
  static const Color onSecondary = Color(0xFFFFFFFF);

  /// Text/icon color rendered on top of [error].
  static const Color onError = Color(0xFFFFFFFF);

  /// Soft surface tint for primary active indicators and info badges.
  static const Color primarySurface = Color(0xFFEFF6FF);

  /// Soft surface tint for incoming/success semantic badges.
  static const Color secondarySurface = Color(0xFFF0FDFA);

  /// Soft surface tint for low-stock and warning badges.
  static const Color warningSurface = Color(0xFFFFFBEB);

  /// Soft surface tint for outgoing/danger semantic badges.
  static const Color errorSurface = Color(0xFFFEF2F2);

  /// Soft neutral tint for inactive or neutral badges.
  static const Color neutralSurface = Color(0xFFF1F5F9);
}
