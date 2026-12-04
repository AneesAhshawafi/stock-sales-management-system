import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';

/// Semantic color category for [SemanticBadge].
enum SemanticTone {
  info,
  incoming,
  success,
  warning,
  outgoing,
  danger,
  neutral,
}

/// Small tinted pill pairing a Lucide icon with an explicit Arabic label so
/// operational status and movement direction never rely on color alone.
class SemanticBadge extends StatelessWidget {
  const SemanticBadge({
    required this.label,
    required this.icon,
    super.key,
    this.tone = SemanticTone.neutral,
  });

  /// Stock receipt / incoming quantity badge (`كمية داخلة`).
  const SemanticBadge.incoming({
    super.key,
    this.label = 'كمية داخلة',
    this.icon = LucideIcons.packagePlus,
  }) : tone = SemanticTone.incoming;

  /// Stock issue / outgoing quantity badge (`كمية خارجة`).
  const SemanticBadge.outgoing({
    super.key,
    this.label = 'كمية خارجة',
    this.icon = LucideIcons.packageMinus,
  }) : tone = SemanticTone.outgoing;

  /// Cashbox incoming amount badge (`مبلغ داخل`).
  const SemanticBadge.cashIn({
    super.key,
    this.label = 'مبلغ داخل',
    this.icon = LucideIcons.arrowDownLeft,
  }) : tone = SemanticTone.incoming;

  /// Cashbox outgoing amount badge (`مبلغ خارج`).
  const SemanticBadge.cashOut({
    super.key,
    this.label = 'مبلغ خارج',
    this.icon = LucideIcons.arrowUpRight,
  }) : tone = SemanticTone.outgoing;

  /// Sales invoice badge (`مبيعات`).
  const SemanticBadge.sale({
    super.key,
    this.label = 'مبيعات',
    this.icon = LucideIcons.shoppingCart,
  }) : tone = SemanticTone.info;

  /// Low-stock warning badge (`مخزون منخفض`).
  const SemanticBadge.lowStock({
    super.key,
    this.label = 'مخزون منخفض',
    this.icon = LucideIcons.alertTriangle,
  }) : tone = SemanticTone.warning;

  /// Posted/approved operation badge (`معتمدة`).
  const SemanticBadge.approved({
    super.key,
    this.label = 'معتمدة',
    this.icon = LucideIcons.check,
  }) : tone = SemanticTone.success;

  final String label;
  final IconData icon;
  final SemanticTone tone;

  @override
  Widget build(BuildContext context) {
    final (foreground, background, borderColor) = _paletteFor(tone);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppSpacing.pillRadius),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelMedium.copyWith(
                color: foreground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static (Color, Color, Color) _paletteFor(SemanticTone tone) => switch (tone) {
    SemanticTone.info => (
      AppColors.primary,
      AppColors.primarySurface,
      const Color(0xFFBFDBFE),
    ),
    SemanticTone.incoming || SemanticTone.success => (
      AppColors.secondary,
      AppColors.secondarySurface,
      const Color(0xFF99F6E4),
    ),
    SemanticTone.warning => (
      AppColors.warning,
      AppColors.warningSurface,
      const Color(0xFFFDE68A),
    ),
    SemanticTone.outgoing || SemanticTone.danger => (
      AppColors.error,
      AppColors.errorSurface,
      const Color(0xFFFECACA),
    ),
    SemanticTone.neutral => (
      AppColors.textSecondary,
      AppColors.neutralSurface,
      AppColors.border,
    ),
  };
}
