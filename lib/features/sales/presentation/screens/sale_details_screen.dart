import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_attachment_field.dart';

import '../../domain/entities/sale_details.dart';
import '../providers/sales_providers.dart';
import '../widgets/sales_back_button.dart';

/// Displays full invoice details (`/sales/:id`): invoice number, datetime,
/// operator name, itemized lines, final total in `YER`, posted document preview,
/// and «عكس الفاتورة» confirmation action.
class SaleDetailsScreen extends ConsumerStatefulWidget {
  const SaleDetailsScreen({required this.saleId, super.key});

  final int saleId;

  @override
  ConsumerState<SaleDetailsScreen> createState() => _SaleDetailsScreenState();
}

class _SaleDetailsScreenState extends ConsumerState<SaleDetailsScreen> {
  bool _isReversing = false;

  Future<void> _confirmAndReverse(SaleDetails details) async {
    final invoiceLabel = details.sale.invoiceNumber ?? '#${details.sale.id}';
    final confirmed = await ConfirmActionDialog.show(
      context,
      title: 'عكس الفاتورة',
      message:
          'سيتم عكس الفاتورة $invoiceLabel وإعادة الكميات إلى المخزون وخصم المبلغ من الخزنة. هل تريد المتابعة؟',
      confirmLabel: 'عكس الفاتورة',
      cancelLabel: 'إلغاء',
      isDestructive: true,
      icon: LucideIcons.rotateCcw,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _isReversing = true;
    });

    try {
      final reverseSale = await ref.read(reverseSaleUseCaseProvider.future);
      await reverseSale(saleId: widget.saleId);
      if (!mounted) return;
      invalidateSalesProviders(ref, saleId: widget.saleId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم عكس الفاتورة $invoiceLabel بنجاح.')),
      );
      popSalesScreen(context, true);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) {
        setState(() {
          _isReversing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailsAsync = ref.watch(saleDetailsProvider(widget.saleId));

    return Scaffold(
      appBar: AppBar(
        leading: const SalesBackButton(),
        title: const Text('تفاصيل الفاتورة'),
      ),
      body: detailsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView(
          icon: LucideIcons.alertTriangle,
          title: 'تعذر تحميل الفاتورة',
          description: error is AppFailure ? error.message : '$error',
          actionLabel: 'إعادة المحاولة',
          onAction: () => ref.invalidate(saleDetailsProvider(widget.saleId)),
        ),
        data: (details) {
          final sale = details.sale;
          final invoiceLabel = sale.invoiceNumber ?? '#${sale.id}';
          final dateTimeLabel =
              '${IsoDate.formatDate(sale.occurredAt)} • ${IsoDate.formatTimeHm(sale.occurredAt)}';

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              invoiceLabel,
                              style: AppTypography.titleLarge.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (sale.isReversed)
                            const SemanticBadge(
                              label: 'معكوسة',
                              icon: LucideIcons.rotateCcw,
                              tone: SemanticTone.danger,
                            )
                          else
                            const SemanticBadge.approved(),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _MetadataRow(
                        icon: LucideIcons.calendar,
                        label: 'التاريخ والوقت',
                        value: dateTimeLabel,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _MetadataRow(
                        icon: LucideIcons.user,
                        label: 'المستخدم',
                        value: details.createdByDisplayName,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'بنود الفاتورة',
                  style: AppTypography.titleMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final line in details.lines) ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                line.productName ?? 'منتج #${line.productId}',
                                style: AppTypography.titleMedium.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              line.lineTotal.format(),
                              style: AppTypography.titleMedium.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${line.quantity.toDisplayString()} ${line.unitName ?? ''} × ${line.unitPrice.format()}',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  backgroundColor: AppColors.primarySurface,
                  borderColor: AppColors.primary.withValues(alpha: 0.25),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'الإجمالي النهائي',
                        style: AppTypography.titleMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        sale.total.format(),
                        style: AppTypography.headlineSmall.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (details.attachment != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  DocumentAttachmentField.posted(
                    attachment: details.attachment!,
                  ),
                ],
                if (sale.isPosted) ...[
                  const SizedBox(height: AppSpacing.xl),
                  DangerButton(
                    label: 'عكس الفاتورة',
                    icon: LucideIcons.rotateCcw,
                    isFullWidth: true,
                    isLoading: _isReversing,
                    onPressed: _isReversing
                        ? null
                        : () => _confirmAndReverse(details),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '$label: ',
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
