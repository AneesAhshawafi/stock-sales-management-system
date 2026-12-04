import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';

import '../widgets/cash_outflow_form_scaffold.dart';

/// Screen for posting a cashbox expense with required description, optional
/// `expenseReceipt` attachment, zero-opening confirmation, and balance check.
class CashExpenseScreen extends ConsumerWidget {
  const CashExpenseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CashOutflowFormScaffold(
      title: 'مصروف جديد',
      submitLabel: 'اعتماد المصروف',
      submitIcon: LucideIcons.check,
      amountHint: 'مثال: 2500',
      descriptionLabel: 'وصف المصروف',
      descriptionHint: 'مثال: فواتير كهرباء أو مصاريف تشغيل',
      isDescriptionRequired: true,
      documentType: DocumentType.expenseReceipt,
      documentLabel: 'سند المصروف (اختياري)',
      successMessage: 'تم تسجيل المصروف بنجاح.',
      onPost:
          ({
            required amount,
            required occurredAt,
            required description,
            required documentDraft,
            required adoptZeroOpeningIfMissing,
          }) async {
            final postExpense = await ref.read(
              postCashExpenseUseCaseProvider.future,
            );
            return postExpense(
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
