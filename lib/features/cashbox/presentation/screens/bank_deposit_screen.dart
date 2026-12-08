import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';

import '../widgets/cash_outflow_form_scaffold.dart';

/// Screen for posting single or batch bank deposits out of the cashbox (or
/// editing an existing posted deposit), with optional description and
/// multi-image `bankDepositSlip` attachments.
class BankDepositScreen extends ConsumerWidget {
  const BankDepositScreen({super.key, this.editTransactionId});

  final int? editTransactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CashOutflowFormScaffold(
      editTransactionId: editTransactionId,
      title: 'إيداع بنكي',
      editTitle: 'تعديل الإيداع البنكي',
      submitLabel: 'اعتماد الإيداع البنكي',
      submitIcon: LucideIcons.landmark,
      amountHint: 'مثال: 25000',
      descriptionLabel: 'الوصف (اختياري)',
      descriptionHint: 'مثال: إيداع نقدي في الحساب البنكي',
      isDescriptionRequired: false,
      documentType: DocumentType.bankDepositSlip,
      documentLabel: 'صورة سند الإيداع البنكي (اختياري)',
      successMessage: 'تم تسجيل الإيداع البنكي بنجاح.',
      addItemLabel: 'إضافة إيداع آخر',
      itemPrefixLabel: 'إيداع',
      onPost:
          ({
            required amount,
            required occurredAt,
            required description,
            required documentDrafts,
            required adoptZeroOpeningIfMissing,
          }) async {
            final postDeposit = await ref.read(
              postBankDepositUseCaseProvider.future,
            );
            return postDeposit(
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
              postBankDepositBatchUseCaseProvider.future,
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
