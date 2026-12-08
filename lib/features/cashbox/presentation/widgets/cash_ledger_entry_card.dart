import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_attachment_field.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';

import '../../domain/entities/cash_direction.dart';
import '../../domain/entities/cash_ledger_entry.dart';
import '../../domain/entities/cash_transaction_status.dart';
import '../../domain/entities/cash_transaction_type.dart';

/// Displays one chronological entry from `cash_transactions` with semantic
/// badges, exact running before/after balances, operator name, optional
/// attachment thumbnail/preview, and reversal action.
class CashLedgerEntryCard extends StatelessWidget {
  const CashLedgerEntryCard({
    required this.entry,
    super.key,
    this.isReversing = false,
    this.onTap,
    this.onReverse,
  });

  final CashLedgerEntry entry;
  final bool isReversing;
  final VoidCallback? onTap;
  final VoidCallback? onReverse;

  @override
  Widget build(BuildContext context) {
    final isIncoming = entry.direction == CashDirection.inDirection;
    final isReversed = entry.status == CashTransactionStatus.reversed;
    final amountColor = isReversed
        ? AppColors.textSecondary
        : (isIncoming ? AppColors.incoming : AppColors.outgoing);
    final formattedDateTime =
        '${IsoDate.formatDate(entry.occurredAt)}  ${IsoDate.formatTimeHm(entry.occurredAt)}';
    final descriptionText =
        (entry.description != null && entry.description!.trim().isNotEmpty)
        ? entry.description!.trim()
        : entry.transactionType.arabicLabel;

    final attachments = entry.effectiveAttachments;

    return AppCard(
      onTap: onTap,
      backgroundColor: isReversed ? AppColors.neutralSurface : AppColors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _buildTypeBadge(entry),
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
                style: AppTypography.numericMedium.copyWith(
                  color: amountColor,
                  decoration: isReversed ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(descriptionText, style: AppTypography.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _MetadataChip(
                icon: LucideIcons.clock,
                text: formattedDateTime,
                isNumeric: true,
              ),
              _MetadataChip(
                icon: LucideIcons.user,
                text: entry.createdByDisplayName,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _BalanceCell(
                    label: 'الرصيد قبل',
                    value: entry.balanceBefore.format(),
                  ),
                ),
                Container(
                  width: 1,
                  height: 28,
                  color: AppColors.border,
                  margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                ),
                Expanded(
                  child: _BalanceCell(
                    label: 'الرصيد بعد',
                    value: entry.balanceAfter.format(),
                  ),
                ),
              ],
            ),
          ),
          if (attachments.length == 1) ...[
            const SizedBox(height: AppSpacing.md),
            DocumentAttachmentField.posted(attachment: attachments.first),
          ] else if (attachments.length > 1) ...[
            const SizedBox(height: AppSpacing.md),
            MultiDocumentAttachmentField.posted(attachments: attachments),
          ],
          if (entry.canReverseFromCashbox && onReverse != null) ...[
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OutlinedButton.icon(
                onPressed: isReversing ? null : onReverse,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.border),
                  minimumSize: const Size(0, 44),
                ),
                icon: isReversing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.danger,
                        ),
                      )
                    : const Icon(LucideIcons.rotateCcw, size: 16),
                label: const Text('عكس/تصحيح'),
              ),
            ),
          ] else if (entry.transactionType == CashTransactionType.sale &&
              entry.status == CashTransactionStatus.posted) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'حركة مرتبطة بفاتورة بيع (تُعكس من شاشة المبيعات)',
              style: AppTypography.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  static SemanticBadge _buildTypeBadge(CashLedgerEntry entry) {
    return switch (entry.transactionType) {
      CashTransactionType.opening => const SemanticBadge(
        label: 'رصيد افتتاحي',
        icon: LucideIcons.wallet,
        tone: SemanticTone.incoming,
      ),
      CashTransactionType.sale => const SemanticBadge.sale(),
      CashTransactionType.expense => const SemanticBadge(
        label: 'مصروف',
        icon: LucideIcons.arrowUpRight,
        tone: SemanticTone.outgoing,
      ),
      CashTransactionType.bankDeposit => const SemanticBadge(
        label: 'إيداع بنكي',
        icon: LucideIcons.landmark,
        tone: SemanticTone.outgoing,
      ),
      CashTransactionType.correction => SemanticBadge(
        label: 'تصحيح',
        icon: LucideIcons.rotateCcw,
        tone: entry.direction == CashDirection.inDirection
            ? SemanticTone.incoming
            : SemanticTone.warning,
      ),
    };
  }
}

class _MetadataChip extends StatelessWidget {
  const _MetadataChip({
    required this.icon,
    required this.text,
    this.isNumeric = false,
  });

  final IconData icon;
  final String text;
  final bool isNumeric;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: isNumeric
                ? AppTypography.asTabular(AppTypography.bodySmall)
                : AppTypography.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _BalanceCell extends StatelessWidget {
  const _BalanceCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppTypography.labelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.numericBody,
        ),
      ],
    );
  }
}
