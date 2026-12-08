import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'app_card.dart';

/// Reminder banner displayed at the top of operation forms (sales, stock,
/// cashbox) showing the active operation date and offering a quick change
/// action. Respects `app_settings.enable_operation_date_reminder`.
class OperationDateReminderBanner extends ConsumerWidget {
  const OperationDateReminderBanner({
    required this.selectedDate,
    required this.onPickDate,
    super.key,
    this.onResetToToday,
    this.forceVisible,
  });

  final DateTime selectedDate;
  final VoidCallback onPickDate;
  final VoidCallback? onResetToToday;
  final bool? forceVisible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminderAsync = ref.watch(enableOperationDateReminderProvider);
    final isVisible = forceVisible ?? (reminderAsync.value ?? true);
    if (!isVisible) {
      return const SizedBox.shrink();
    }

    final today = ref.watch(clockProvider).now();
    final isDifferentFromToday =
        selectedDate.year != today.year ||
        selectedDate.month != today.month ||
        selectedDate.day != today.day;

    final borderColor = isDifferentFromToday
        ? AppColors.warning
        : AppColors.primary.withValues(alpha: 0.35);
    final backgroundColor = isDifferentFromToday
        ? AppColors.warningSurface
        : AppColors.primarySurface;
    final iconColor = isDifferentFromToday
        ? AppColors.warning
        : AppColors.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        backgroundColor: backgroundColor,
        borderColor: borderColor,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Icon(
              isDifferentFromToday
                  ? LucideIcons.calendarClock
                  : LucideIcons.calendarCheck2,
              size: 18,
              color: iconColor,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isDifferentFromToday
                        ? 'تنبيه: تاريخ العملية مختلف عن اليوم (${IsoDate.formatDate(selectedDate)})'
                        : 'تاريخ العملية الحالي: ${IsoDate.formatDate(selectedDate)}',
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'تأكد من التاريخ المناسب قبل اعتماد العملية أو اضغط لتغييره.',
                    style: AppTypography.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                if (isDifferentFromToday && onResetToToday != null)
                  TextButton(
                    onPressed: onResetToToday,
                    child: const Text('اليوم'),
                  ),
                TextButton(
                  onPressed: onPickDate,
                  child: const Text('تغيير التاريخ'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
