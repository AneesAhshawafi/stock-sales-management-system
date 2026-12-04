import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_preview_summary.dart';
import 'package:stock_sales_management_system/features/backup_restore/presentation/controllers/backup_restore_controller.dart';

/// Backup & Restore screen supporting external SAF `.ssmsbackup` export and
/// staged verify-before-swap restore.
class BackupRestoreScreen extends ConsumerWidget {
  const BackupRestoreScreen({super.key});

  Future<void> _handleRestoreFlow(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(backupRestoreControllerProvider.notifier);
    final inspection = await controller.pickAndInspectBackup();
    if (inspection == null || !context.mounted) return;

    final confirmed = await ConfirmActionDialog.show(
      context,
      title: 'تأكيد استعادة النسخة الاحتياطية',
      message: _buildPreviewMessage(inspection.summary),
      confirmLabel: 'استعادة واستبدال البيانات',
      cancelLabel: 'إلغاء',
      isDestructive: true,
      icon: LucideIcons.hardDriveUpload,
    );

    if (!confirmed || !context.mounted) return;
    await controller.confirmRestore(inspection);
  }

  static String _buildPreviewMessage(BackupPreviewSummary summary) {
    final dateStr =
        '${IsoDate.formatDate(summary.createdAt)} ${IsoDate.formatTimeHm(summary.createdAt)}';
    final productsCount = summary.tableRowCounts['products'] ?? 0;
    final salesCount = summary.tableRowCounts['sales'] ?? 0;
    final movementsCount = summary.tableRowCounts['stock_movements'] ?? 0;
    final cashCount = summary.tableRowCounts['cash_transactions'] ?? 0;

    return 'سيتم استبدال جميع البيانات الحالية بمحتوى النسخة الاحتياطية:\n'
        '• تاريخ الإنشاء: $dateStr\n'
        '• إصدار المخطط: v${summary.schemaVersion}\n'
        '• المنتجات: $productsCount | الفواتير: $salesCount\n'
        '• حركات المخزون: $movementsCount | حركات الخزنة: $cashCount\n'
        '• صور المستندات: ${summary.documentCount}\n\n'
        'هل أنت متأكد من المتابعة؟';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(backupRestoreControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('النسخ الاحتياطي والاستعادة')),
      body: asyncState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Text(
            'تعذر تحميل حالة النسخ الاحتياطي.',
            style: AppTypography.titleMedium,
          ),
        ),
        data: (viewState) => _buildContent(context, ref, viewState),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    BackupRestoreViewState viewState,
  ) {
    final lastBackupText = viewState.lastBackupAt != null
        ? '${IsoDate.formatDate(viewState.lastBackupAt!)} • ${IsoDate.formatTimeHm(viewState.lastBackupAt!)}'
        : 'لم تُنشأ نسخة احتياطية بعد';

    return ListView(
      padding: AppSpacing.pagePadding,
      children: [
        // Important Android uninstall notice
        AppCard(
          backgroundColor: AppColors.warningSurface,
          borderColor: const Color(0xFFFDE68A),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.alertTriangle,
                color: AppColors.warning,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تنبيه مهم حول البيانات المحلية',
                      style: AppTypography.titleSmall.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'حذف التطبيق من نظام أندرويد يؤدي إلى مسح قاعدة البيانات وصور المستندات المخزنة محلياً. احرص على تصدير نسخة احتياطية وحفظها في مكان خارجي آمن.',
                      style: AppTypography.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        if (viewState.errorMessage != null) ...[
          AppCard(
            backgroundColor: AppColors.errorSurface,
            borderColor: const Color(0xFFFECACA),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.xCircle,
                  color: AppColors.error,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    viewState.errorMessage!,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        if (viewState.successMessage != null) ...[
          AppCard(
            backgroundColor: AppColors.secondarySurface,
            borderColor: const Color(0xFF99F6E4),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.checkCircle2,
                  color: AppColors.secondary,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    viewState.successMessage!,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        // Status & Actions card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('حالة النسخ الاحتياطي', style: AppTypography.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'آخر نسخة احتياطية',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(lastBackupText, style: AppTypography.numericBody),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              PrimaryButton(
                label: 'إنشاء نسخة احتياطية',
                icon: LucideIcons.hardDriveDownload,
                isFullWidth: true,
                isLoading: viewState.isBusy,
                onPressed: viewState.isBusy
                    ? null
                    : () => ref
                          .read(backupRestoreControllerProvider.notifier)
                          .createBackup(),
              ),
              const SizedBox(height: AppSpacing.md),
              SecondaryButton(
                label: 'استعادة نسخة احتياطية',
                icon: LucideIcons.hardDriveUpload,
                isFullWidth: true,
                isLoading: viewState.isBusy,
                onPressed: viewState.isBusy
                    ? null
                    : () => _handleRestoreFlow(context, ref),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
