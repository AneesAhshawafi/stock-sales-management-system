import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';

import '../../domain/entities/stock_ledger_entry.dart';
import '../../domain/entities/stock_movement_type.dart';
import '../providers/inventory_providers.dart';
import '../widgets/inventory_back_button.dart';
import '../widgets/stock_semantic_badges.dart';
import 'stock_issue_screen.dart';
import 'stock_opening_screen.dart';
import 'stock_receipt_screen.dart';
import 'stock_transfer_screen.dart';

/// Displays complete details, warehouse routing, product lines, attachments,
/// reversal lineage, and Edit/Reverse actions for a stock movement.
class StockMovementDetailsScreen extends ConsumerStatefulWidget {
  const StockMovementDetailsScreen({required this.movementId, super.key});

  final int movementId;

  @override
  ConsumerState<StockMovementDetailsScreen> createState() =>
      _StockMovementDetailsScreenState();
}

class _StockMovementDetailsScreenState
    extends ConsumerState<StockMovementDetailsScreen> {
  bool _isReversing = false;

  Future<void> _openEdit(StockLedgerEntry entry) async {
    final Widget screen = switch (entry.movementType) {
      StockMovementType.opening => StockOpeningScreen(editMovementId: entry.id),
      StockMovementType.receipt => StockReceiptScreen(editMovementId: entry.id),
      StockMovementType.issue => StockIssueScreen(editMovementId: entry.id),
      StockMovementType.transfer => StockTransferScreen(
        editMovementId: entry.id,
      ),
      StockMovementType.sale || StockMovementType.correction =>
        throw UnsupportedError('لا يمكن تعديل هذا النوع من الحركات.'),
    };

    final updated = await Navigator.of(context)
        .push<bool>(MaterialPageRoute<bool>(builder: (_) => screen));
    if (updated == true && mounted) {
      ref.invalidate(stockMovementDetailsProvider(widget.movementId));
    }
  }

  Future<void> _reverseEntry(StockLedgerEntry entry) async {
    if (_isReversing) return;

    final confirmed = await ConfirmActionDialog.show(
      context,
      title: 'عكس الحركة',
      message:
          'سيتم تسجيل حركة تصحيح عكسية للحركة #${entry.id} وإبقاء السجل الأصلي للتدقيق. هل تريد المتابعة؟',
      confirmLabel: 'عكس الحركة',
      cancelLabel: 'إلغاء',
      isDestructive: true,
      icon: LucideIcons.rotateCcw,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isReversing = true);
    try {
      final useCase = await ref.read(
        reverseStockMovementUseCaseProvider.future,
      );
      await useCase(
        movementId: entry.id,
        occurredAt: ref.read(clockProvider).now(),
      );
      if (!mounted) return;
      invalidateInventoryProviders(ref);
      AppSnackBarFeedback.showSuccess(
        context,
        'تم عكس الحركة وتسجيل حركة التصحيح بنجاح.',
      );
    } catch (error) {
      if (!mounted) return;
      AppSnackBarFeedback.showError(context, error);
    } finally {
      if (mounted) {
        setState(() => _isReversing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailsAsync = ref.watch(
      stockMovementDetailsProvider(widget.movementId),
    );

    return AsyncOperationOverlay(
      isBusy: _isReversing,
      busyLabel: 'جاري عكس الحركة...',
      child: Scaffold(
        appBar: AppBar(
          title: Text('تفاصيل الحركة #${widget.movementId}'),
          leading: const InventoryBackButton(),
        ),
        body: detailsAsync.when(
          loading: () => const Padding(
            padding: AppSpacing.pagePadding,
            child: EmptyStateView(
              icon: LucideIcons.receiptText,
              title: 'جاري تحميل تفاصيل الحركة...',
            ),
          ),
          error: (error, _) => Padding(
            padding: AppSpacing.pagePadding,
            child: EmptyStateView(
              icon: LucideIcons.alertTriangle,
              title: 'تعذر تحميل تفاصيل الحركة',
              description: error is AppFailure
                  ? error.message
                  : AppErrorMessages.unexpected,
              actionLabel: 'إعادة المحاولة',
              actionIcon: LucideIcons.refreshCw,
              onAction: () => ref.invalidate(
                stockMovementDetailsProvider(widget.movementId),
              ),
            ),
          ),
          data: (entry) {
            if (entry == null) {
              return const Padding(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.searchX,
                  title: 'الحركة غير موجودة',
                  description: 'تعذر العثور على حركة المخزون المطلوبة.',
                ),
              );
            }

            final timestamp =
                '${IsoDate.formatDate(entry.occurredAt)}  ${IsoDate.formatTimeHm(entry.occurredAt)}';
            final attachments = entry.effectiveAttachments;

            return ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: <Widget>[
                          StockMovementTypeBadge(type: entry.movementType),
                          if (entry.movementType != StockMovementType.transfer)
                            MovementDirectionBadge(direction: entry.direction),
                          LedgerStatusBadge(status: entry.status),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (entry.movementType == StockMovementType.transfer) ...[
                        _DetailRow(
                          label: 'من مخزن',
                          value: entry.warehouseName,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        _DetailRow(
                          label: 'إلى مخزن',
                          value: entry.targetWarehouseName ?? '-',
                        ),
                      ] else ...[
                        _DetailRow(label: 'المخزن', value: entry.warehouseName),
                      ],
                      const SizedBox(height: AppSpacing.xs),
                      _DetailRow(
                        label: 'التاريخ والوقت',
                        value: timestamp,
                        isTabular: true,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _DetailRow(
                        label: 'المستخدم',
                        value: entry.createdByDisplayName,
                      ),
                      if (entry.documentNumber != null &&
                          entry.documentNumber!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _DetailRow(
                          label: 'رقم المستند',
                          value: entry.documentNumber!,
                          isTabular: true,
                        ),
                      ],
                      if (entry.description != null &&
                          entry.description!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _DetailRow(label: 'الوصف', value: entry.description!),
                      ],
                      if (entry.reversedId != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _DetailRow(
                          label: 'عكس للحركة',
                          value: '#${entry.reversedId}',
                          valueColor: AppColors.warning,
                        ),
                      ],
                      if (entry.reversedByMovementId != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _DetailRow(
                          label: 'عُكست بالحركة',
                          value: '#${entry.reversedByMovementId}',
                          valueColor: AppColors.textSecondary,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'الأصناف (${entry.lines.length})',
                        style: AppTypography.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      for (var i = 0; i < entry.lines.length; i++) ...[
                        if (i > 0) const Divider(),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xs,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  entry.lines[i].productName ??
                                      '#${entry.lines[i].productId}',
                                  style: AppTypography.titleSmall,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                '${entry.lines[i].quantity.toDisplayString()} ${entry.lines[i].unitName ?? ''}'
                                    .trim(),
                                style: AppTypography.numericMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (attachments.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  MultiDocumentAttachmentField.posted(attachments: attachments),
                ],
                const SizedBox(height: AppSpacing.lg),
                if (entry.saleId != null) ...[
                  SecondaryButton(
                    label: 'عرض فاتورة البيع #${entry.saleId}',
                    icon: LucideIcons.receipt,
                    isFullWidth: true,
                    onPressed: () {
                      GoRouter.maybeOf(context)?.push('/sales/${entry.saleId}');
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (entry.canBeEdited) ...[
                  PrimaryButton(
                    label: 'تعديل العملية',
                    icon: LucideIcons.pencil,
                    isFullWidth: true,
                    onPressed: () => _openEdit(entry),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (entry.canBeReversed)
                  SecondaryButton(
                    label: 'عكس الحركة',
                    icon: LucideIcons.rotateCcw,
                    isFullWidth: true,
                    isLoading: _isReversing,
                    onPressed: () => _reverseEntry(entry),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.isTabular = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool isTabular;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final baseStyle = isTabular
        ? AppTypography.asTabular(AppTypography.bodyMedium)
        : AppTypography.bodyMedium;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '$label: ',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: baseStyle.copyWith(
              color: valueColor ?? AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
