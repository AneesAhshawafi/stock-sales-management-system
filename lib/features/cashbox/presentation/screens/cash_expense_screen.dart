import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';

import '../widgets/cash_outflow_form_scaffold.dart';

/// Screen for posting single or batch cashbox expenses (or editing an existing
/// posted expense), with required description, optional multi-image `expenseReceipt`
/// attachments, zero-opening confirmation, and balance check.
class CashExpenseScreen extends ConsumerWidget {
  const CashExpenseScreen({super.key, this.editTransactionId});

  final int? editTransactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CashOutflowFormScaffold(
      editTransactionId: editTransactionId,
      title: 'مصروف جديد',
      editTitle: 'تعديل المصروف',
      submitLabel: 'اعتماد المصروف',
      submitIcon: LucideIcons.check,
      amountHint: 'مثال: 2500',
      descriptionLabel: 'وصف المصروف',
      descriptionHint: 'مثال: فواتير كهرباء أو مصاريف تشغيل',
      isDescriptionRequired: true,
      documentType: DocumentType.expenseReceipt,
      documentLabel: 'سند المصروف (اختياري)',
      successMessage: 'تم تسجيل المصروف بنجاح.',
      addItemLabel: 'إضافة مصروف آخر',
      itemPrefixLabel: 'مصروف',
      onPost:
          ({
            required amount,
            required occurredAt,
            required description,
            required documentDrafts,
            required adoptZeroOpeningIfMissing,
          }) async {
            final postExpense = await ref.read(
              postCashExpenseUseCaseProvider.future,
            );
            return postExpense(
              amount: amount,
              occurredAt: occurredAt,
              description: description,
              documentDraft: documentDrafts.isEmpty
                  ? null
                  : documentDrafts.first,
              documentDrafts: documentDrafts,
              adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
            );
          },
      onPostBatch:
          ({
            required items,
            required occurredAt,
            required adoptZeroOpeningIfMissing,
          }) async {
            final postBatch = await ref.read(
              postCashExpenseBatchUseCaseProvider.future,
            );
            return postBatch(
              items: items,
              occurredAt: occurredAt,
              adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
            );
          },
      onLoadExisting: (id) async {
        final getDetails = await ref.read(
          getCashTransactionDetailsUseCaseProvider.future,
        );
        return getDetails(id);
      },
      onUpdate:
          ({
            required transactionId,
            required amount,
            required occurredAt,
            required description,
            required addedDocuments,
            required removedDocumentIds,
          }) async {
            final updateUseCase = await ref.read(
              updateCashTransactionUseCaseProvider.future,
            );
            return updateUseCase(
              transactionId: transactionId,
              amount: amount,
              occurredAt: occurredAt,
              description: description,
              addedDocuments: addedDocuments,
              removedDocumentIds: removedDocumentIds,
            );
          },
    );
  }
}
