import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';

import '../../domain/entities/cash_direction.dart';
import '../../domain/entities/cash_ledger_entry.dart';
import '../../domain/entities/cash_transaction_status.dart';
import '../../domain/entities/cash_transaction_type.dart';
import '../providers/cashbox_providers.dart';
import '../widgets/cashbox_back_button.dart';
import 'bank_deposit_screen.dart';
import 'cash_expense_screen.dart';
import 'cash_opening_screen.dart';

/// Displays complete chronological details, running before/after balances,
/// multi-image attachments, reversal lineage, and Edit/Reverse actions for a
/// single cashbox transaction.
class CashTransactionDetailsScreen extends ConsumerStatefulWidget {
  const CashTransactionDetailsScreen({required this.transactionId, super.key});

  final int transactionId;

  @override
  ConsumerState<CashTransactionDetailsScreen> createState() =>
      _CashTransactionDetailsScreenState();
}

class _CashTransactionDetailsScreenState
    extends ConsumerState<CashTransactionDetailsScreen> {
  bool _isReversing = false;

  Future<void> _openEdit(CashLedgerEntry entry) async {
    final Widget screen = switch (entry.transactionType) {
      CashTransactionType.opening => CashOpeningScreen(
        editTransactionId: entry.id,
      ),
      CashTransactionType.expense => CashExpenseScreen(
        editTransactionId: entry.id,
      ),
      CashTransactionType.bankDeposit => BankDepositScreen(
        editTransactionId: entry.id,
      ),
      CashTransactionType.sale || CashTransactionType.correction =>
        throw UnsupportedError('لا يمكن تعديل هذا النوع من الحركات مباشرة.'),
    };

    await Navigator.of(context)
        .push<Object?>(MaterialPageRoute<Object?>(builder: (_) => screen));
    if (mounted) {
      ref.invalidate(cashTransactionDetailsProvider(widget.transactionId));
    }
  }

  Future<void> _reverseEntry(CashLedgerEntry entry) async {
    if (_isReversing) return;
    final confirmed = await ConfirmActionDialog.show(
      context,
      title: 'عكس وتصحيح العملية',
      message:
          'سيتم تسجيل حركة تصحيح عكسية بمبلغ ${entry.amount.format()} دون حذف السجل الأصلي. هل تريد المتابعة؟',
      confirmLabel: 'تأكيد',
      cancelLabel: 'إلغاء',
      isDestructive: true,
      icon: LucideIcons.rotateCcw,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isReversing = true);
    try {
      await ref.read(cashLedgerProvider.notifier).reverseEntry(entry);
      if (!mounted) return;
      invalidateCashboxProviders(ref);
      AppSnackBarFeedback.showSuccess(
        context,
        'تم عكس العملية وتسجيل حركة التصحيح.',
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
      cashTransactionDetailsProvider(widget.transactionId),
    );

    return AsyncOperationOverlay(
      isBusy: _isReversing,
      busyLabel: 'جاري عكس العملية...',
      child: Scaffold(
        appBar: AppBar(
          title: Text('تفاصيل العملية #${widget.transactionId}'),
          leading: const CashboxBackButton(),
        ),
        body: detailsAsync.when(
          loading: () => const Padding(
            padding: AppSpacing.pagePadding,
            child: EmptyStateView(
              icon: LucideIcons.wallet,
              title: 'جاري تحميل تفاصيل العملية...',
            ),
          ),
          error: (error, _) => Padding(
            padding: AppSpacing.pagePadding,
            child: EmptyStateView(
              icon: LucideIcons.alertTriangle,
              title: 'تعذر تحميل تفاصيل العملية',
              description: error is AppFailure
                  ? error.message
                  : AppErrorMessages.unexpected,
              actionLabel: 'إعادة المحاولة',
              actionIcon: LucideIcons.refreshCw,
              onAction: () => ref.invalidate(
                cashTransactionDetailsProvider(widget.transactionId),
              ),
            ),
          ),
          data: (entry) {
            if (entry == null) {
              return const Padding(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.searchX,
                  title: 'العملية غير موجودة',
                  description: 'تعذر العثور على الحركة المالية المطلوبة.',
                ),
              );
            }

            final isIncoming = entry.direction == CashDirection.inDirection;
            final isReversed = entry.status == CashTransactionStatus.reversed;
            final formattedDateTime =
                '${IsoDate.formatDate(entry.occurredAt)}  ${IsoDate.formatTimeHm(entry.occurredAt)}';
            final attachments = entry.effectiveAttachments;

            return ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: <Widget>[
                                SemanticBadge(
                                  label: entry.transactionType.arabicLabel,
                                  icon: LucideIcons.wallet,
                                  tone: isIncoming
                                      ? SemanticTone.incoming
                                      : SemanticTone.outgoing,
                                ),
                                isIncoming
                                    ? const SemanticBadge.cashIn()
                                    : const SemanticBadge.cashOut(),
                                if (isReversed)
                                  const SemanticBadge(
                                    label: 'معكوسة',
                                    icon: LucideIcons.rotateCcw,
                                    tone: SemanticTone.neutral,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            entry.amount.format(),
                            style: AppTypography.numericLarge.copyWith(
                              color: isReversed
                                  ? AppColors.textSecondary
                                  : (isIncoming
                                        ? AppColors.incoming
                                        : AppColors.outgoing),
                              decoration: isReversed
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _InfoRow(
                        label: 'الوصف',
                        value:
                            (entry.description != null &&
                                entry.description!.trim().isNotEmpty)
                            ? entry.description!.trim()
                            : entry.transactionType.arabicLabel,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _InfoRow(
                        label: 'التاريخ والوقت',
                        value: formattedDateTime,
                        isTabular: true,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _InfoRow(
                        label: 'المستخدم',
                        value: entry.createdByDisplayName,
                      ),
                      if (entry.reversedId != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _InfoRow(
                          label: 'عكس للعملية',
                          value: '#${entry.reversedId}',
                          valueColor: AppColors.warning,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text('الرصيد قبل', style: AppTypography.labelSmall),
                            const SizedBox(height: 4),
                            Text(
                              entry.balanceBefore.format(),
                              style: AppTypography.numericMedium,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: AppColors.border,
                        margin: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text('الرصيد بعد', style: AppTypography.labelSmall),
                            const SizedBox(height: 4),
                            Text(
                              entry.balanceAfter.format(),
                              style: AppTypography.numericMedium.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                if (entry.canReverseFromCashbox)
                  SecondaryButton(
                    label: 'عكس/تصحيح',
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

class _InfoRow extends StatelessWidget {
  const _InfoRow({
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
