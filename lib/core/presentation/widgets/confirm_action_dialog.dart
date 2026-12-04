import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/app_buttons.dart';

/// Confirmation dialog for sensitive or destructive operations.
///
/// Use [ConfirmActionDialog.show] to present the dialog and receive `true` when
/// confirmed or `false` when cancelled/dismissed.
class ConfirmActionDialog extends StatelessWidget {
  const ConfirmActionDialog({
    required this.title,
    required this.message,
    super.key,
    this.confirmLabel = 'تأكيد',
    this.cancelLabel = 'إلغاء',
    this.isDestructive = false,
    this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;
  final IconData? icon;

  /// Displays [ConfirmActionDialog] and resolves to `true` on confirmation.
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'تأكيد',
    String cancelLabel = 'إلغاء',
    bool isDestructive = false,
    IconData? icon,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => ConfirmActionDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        isDestructive: isDestructive,
        icon: icon,
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = isDestructive ? AppColors.danger : AppColors.primary;
    final tintColor = isDestructive
        ? AppColors.errorSurface
        : AppColors.primarySurface;
    final resolvedIcon =
        icon ?? (isDestructive ? LucideIcons.alertTriangle : LucideIcons.check);

    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tintColor,
                  borderRadius: BorderRadius.circular(AppSpacing.sm),
                ),
                alignment: Alignment.center,
                child: Icon(resolvedIcon, size: 20, color: accentColor),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(title, style: AppTypography.titleLarge)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            message,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: cancelLabel,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: isDestructive
                    ? DangerButton(
                        label: confirmLabel,
                        onPressed: () => Navigator.of(context).pop(true),
                      )
                    : PrimaryButton(
                        label: confirmLabel,
                        onPressed: () => Navigator.of(context).pop(true),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
