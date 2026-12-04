import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';

import '../widgets/cash_outflow_form_scaffold.dart';

/// Screen for posting a bank deposit out of the cashbox with optional
/// description, optional `bankDepositSlip` attachment, zero-opening
/// confirmation, and balance check.
class BankDepositScreen extends ConsumerWidget {
  const BankDepositScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CashOutflowFormScaffold(
      title: 'إيداع بنكي',
      submitLabel: 'اعتماد الإيداع البنكي',
      submitIcon: LucideIcons.landmark,
      amountHint: 'مثال: 25000',
      descriptionLabel: 'الوصف (اختياري)',
      descriptionHint: 'مثال: إيداع نقدي في الحساب البنكي',
      isDescriptionRequired: false,
      documentType: DocumentType.bankDepositSlip,
      documentLabel: 'صورة سند الإيداع البنكي (اختياري)',
      successMessage: 'تم تسجيل الإيداع البنكي بنجاح.',
      onPost:
          ({
            required amount,
            required occurredAt,
            required description,
            required documentDraft,
            required adoptZeroOpeningIfMissing,
          }) async {
            final postDeposit = await ref.read(
              postBankDepositUseCaseProvider.future,
            );
            return postDeposit(
              amount: amount,
              occurredAt: occurredAt,
              description: description,
              documentDraft: documentDraft,
              adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
            );
          },
    );
  }
}
