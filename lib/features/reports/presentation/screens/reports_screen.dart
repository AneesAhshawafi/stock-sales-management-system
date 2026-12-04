import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/entities/report_type.dart';
import '../providers/reports_controller.dart';
import 'report_pdf_preview_screen.dart';

/// Primary Reports tab (`/reports`): date picker, report type selector
/// (`التقرير المالي اليومي` / `تقرير حركة المخزون اليومي`), preview, and PDF
/// export/share.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<void> _pickDate(
    BuildContext context,
    WidgetRef ref,
    DateTime currentDate,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null) return;
    await ref.read(reportsControllerProvider.notifier).setDate(picked);
  }

  Future<void> _handlePreviewPdf(
    BuildContext context,
    WidgetRef ref,
    ReportsViewState viewState,
  ) async {
    try {
      final bytes = await ref
          .read(reportsControllerProvider.notifier)
          .buildPreviewPdfBytes();
      if (!context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ReportPdfPreviewScreen(
            title:
                '${viewState.selectedType.arabicTitle} (${IsoDate.formatDate(viewState.selectedDate)})',
            pdfBytes: bytes,
            onShare: () => _handleExport(context, ref),
          ),
        ),
      );
    } on AppFailure catch (failure) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('تعذر تجهيز معاينة PDF.')));
    }
  }

  Future<void> _handleExport(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(reportsControllerProvider.notifier).exportPdf();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('تم تجهيز ملف PDF بنجاح.')),
        );
    } on AppFailure catch (failure) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('تعذر تصدير ملف PDF.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(reportsControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('التقارير')),
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.alertTriangle,
            title: 'تعذر تحميل التقرير',
            description: error is AppFailure
                ? error.message
                : AppErrorMessages.unexpected,
            actionLabel: 'إعادة المحاولة',
            onAction: () =>
                ref.read(reportsControllerProvider.notifier).refreshReport(),
          ),
        ),
        data: (viewState) => RefreshIndicator(
          onRefresh: () =>
              ref.read(reportsControllerProvider.notifier).refreshReport(),
          child: ListView(
            padding: AppSpacing.pagePadding,
            children: <Widget>[
              _ReportControlsCard(
                selectedDate: viewState.selectedDate,
                selectedType: viewState.selectedType,
                isExporting: viewState.isExporting,
                onPickDate: () =>
                    _pickDate(context, ref, viewState.selectedDate),
                onTypeChanged: (type) => ref
                    .read(reportsControllerProvider.notifier)
                    .setReportType(type),
                onViewReport: () => _handlePreviewPdf(context, ref, viewState),
                onExportPdf: () => _handleExport(context, ref),
              ),
              const SizedBox(height: AppSpacing.lg),
              MotionStateSwitcher(
                child: KeyedSubtree(
                  key: ValueKey<String>(
                    '${viewState.selectedType.name}_${IsoDate.formatDate(viewState.selectedDate)}',
                  ),
                  child: viewState.selectedType == ReportType.dailyFinancial
                      ? _FinancialReportPreview(
                          report: viewState.financialReport,
                        )
                      : _InventoryReportPreview(
                          report: viewState.inventoryReport,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportControlsCard extends StatelessWidget {
  const _ReportControlsCard({
    required this.selectedDate,
    required this.selectedType,
    required this.isExporting,
    required this.onPickDate,
    required this.onTypeChanged,
    required this.onViewReport,
    required this.onExportPdf,
  });

  final DateTime selectedDate;
  final ReportType selectedType;
  final bool isExporting;
  final VoidCallback onPickDate;
  final ValueChanged<ReportType> onTypeChanged;
  final VoidCallback onViewReport;
  final VoidCallback onExportPdf;

  @override
  Widget build(BuildContext context) {
    final formattedDate = IsoDate.formatDate(selectedDate);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('إعدادات التقرير', style: AppTypography.titleMedium),
          const SizedBox(height: AppSpacing.md),
          InkWell(
            onTap: onPickDate,
            borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    LucideIcons.calendar,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text('تاريخ التقرير:', style: AppTypography.titleSmall),
                  const Spacer(),
                  Text(
                    formattedDate,
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<ReportType>(
            showSelectedIcon: false,
            segments: const <ButtonSegment<ReportType>>[
              ButtonSegment<ReportType>(
                value: ReportType.dailyFinancial,
                label: Text('التقرير المالي اليومي'),
              ),
              ButtonSegment<ReportType>(
                value: ReportType.dailyInventory,
                label: Text('تقرير حركة المخزون اليومي'),
              ),
            ],
            selected: <ReportType>{selectedType},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onTypeChanged(selection.first);
              }
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: PrimaryButton(
                  label: 'معاينة PDF',
                  icon: LucideIcons.fileText,
                  isLoading: isExporting,
                  onPressed: isExporting ? null : onViewReport,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: SecondaryButton(
                  label: 'تصدير / مشاركة PDF',
                  icon: LucideIcons.share2,
                  isLoading: isExporting,
                  onPressed: isExporting ? null : onExportPdf,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FinancialReportPreview extends StatelessWidget {
  const _FinancialReportPreview({required this.report});

  final DailyFinancialReport? report;

  @override
  Widget build(BuildContext context) {
    final data = report;
    if (data == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    ReportType.dailyFinancial.arabicTitle,
                    style: AppTypography.titleMedium,
                  ),
                  Text(
                    'ر.ي (${data.currency})',
                    style: AppTypography.labelMedium.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text('التاريخ: ${data.date}', style: AppTypography.bodySmall),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  _SummaryChip(
                    label: 'رصيد بداية اليوم',
                    value: data.openingDayBalance.format(),
                    color: AppColors.textPrimary,
                  ),
                  _SummaryChip(
                    label: 'إجمالي الداخل',
                    value: data.totalIncoming.format(),
                    color: AppColors.incoming,
                  ),
                  _SummaryChip(
                    label: 'إجمالي الخارج',
                    value: data.totalOutgoing.format(),
                    color: AppColors.outgoing,
                  ),
                  _SummaryChip(
                    label: 'الرصيد النهائي',
                    value: data.closingBalance.format(),
                    color: AppColors.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (data.entries.isEmpty)
          const EmptyStateView(
            icon: LucideIcons.wallet,
            title: 'لا توجد عمليات مالية',
            description: 'لم تُسجل أي عمليات مالية في هذا اليوم.',
          )
        else
          for (final entry in data.entries) ...<Widget>[
            _FinancialEntryCard(entry: entry),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _FinancialEntryCard extends StatelessWidget {
  const _FinancialEntryCard({required this.entry});

  final DailyFinancialEntry entry;

  @override
  Widget build(BuildContext context) {
    final isIncoming = entry.direction == CashDirection.inDirection;
    final badge = switch (entry.transactionType) {
      CashTransactionType.sale => const SemanticBadge.sale(),
      _ =>
        isIncoming
            ? const SemanticBadge.cashIn()
            : const SemanticBadge.cashOut(),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              badge,
              const SizedBox(width: AppSpacing.sm),
              Text(
                IsoDate.formatTimeHm(entry.occurredAt),
                style: AppTypography.bodySmall,
              ),
              const Spacer(),
              Text(
                '${isIncoming ? '+' : '-'}${entry.amount.format()}',
                style: AppTypography.titleSmall.copyWith(
                  color: isIncoming ? AppColors.incoming : AppColors.outgoing,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(entry.description, style: AppTypography.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'الرصيد قبل: ${entry.balanceBefore.format()}  •  بعد: ${entry.balanceAfter.format()}',
            style: AppTypography.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              Text(
                'المستخدم: ${entry.operatorName}',
                style: AppTypography.bodySmall,
              ),
              if (entry.hasAttachment) ...<Widget>[
                const Spacer(),
                const SemanticBadge(
                  label: 'مستند مرفق',
                  icon: LucideIcons.fileImage,
                  tone: SemanticTone.info,
                ),
              ],
            ],
          ),
          if (entry.saleLines.isNotEmpty) ...<Widget>[
            const Divider(height: AppSpacing.lg),
            Text(
              'تفاصيل الفاتورة ${entry.invoiceNumber ?? ''}',
              style: AppTypography.labelMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final line in entry.saleLines)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${line.productName} (${line.quantity.toDisplayString()} ${line.unitName})',
                        style: AppTypography.bodySmall,
                      ),
                    ),
                    Text(
                      line.lineTotal.format(),
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _InventoryReportPreview extends StatelessWidget {
  const _InventoryReportPreview({required this.report});

  final DailyInventoryReport? report;

  @override
  Widget build(BuildContext context) {
    final data = report;
    if (data == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    ReportType.dailyInventory.arabicTitle,
                    style: AppTypography.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text('التاريخ: ${data.date}', style: AppTypography.bodySmall),
                ],
              ),
              SemanticBadge(
                label: '${data.entries.length} حركة',
                icon: LucideIcons.boxes,
                tone: SemanticTone.info,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (data.entries.isEmpty)
          const EmptyStateView(
            icon: LucideIcons.boxes,
            title: 'لا توجد حركات مخزون',
            description: 'لم تُسجل أي حركات مخزون في هذا اليوم.',
          )
        else
          for (final entry in data.entries) ...<Widget>[
            _InventoryEntryCard(entry: entry),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _InventoryEntryCard extends StatelessWidget {
  const _InventoryEntryCard({required this.entry});

  final DailyInventoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final isIncoming = entry.direction == MovementDirection.inDirection;
    final badge = switch (entry.movementType) {
      StockMovementType.sale => const SemanticBadge.sale(),
      _ =>
        isIncoming
            ? const SemanticBadge.incoming()
            : const SemanticBadge.outgoing(),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              badge,
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(entry.productName, style: AppTypography.titleSmall),
              ),
              Text(
                '${isIncoming ? '+' : '-'}${entry.quantity.toDisplayString()} ${entry.unitName}',
                style: AppTypography.titleSmall.copyWith(
                  color: isIncoming ? AppColors.incoming : AppColors.outgoing,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(entry.description, style: AppTypography.bodyMedium),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              Text(
                'المصدر: ${entry.sourceLabel}',
                style: AppTypography.bodySmall,
              ),
              if (entry.hasAttachment) ...<Widget>[
                const Spacer(),
                const SemanticBadge(
                  label: 'مستند مرفق',
                  icon: LucideIcons.fileImage,
                  tone: SemanticTone.info,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: AppTypography.bodySmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTypography.titleSmall.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
