import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_attachment_field.dart';

import '../../domain/entities/cash_ledger_entry.dart';
import '../../domain/entities/cashbox_validation_messages.dart';
import '../providers/cashbox_providers.dart';
import 'cashbox_back_button.dart';
import 'cashbox_date_time_field.dart';
import 'cashbox_error_banner.dart';

/// Shared form scaffold for cashbox outflow operations (`CashExpenseScreen`
/// and `BankDepositScreen`), handling validation, zero-opening confirmation,
/// insufficient-cash checks, and optional document attachment staging/cleanup.
class CashOutflowFormScaffold extends ConsumerStatefulWidget {
  const CashOutflowFormScaffold({
    required this.title,
    required this.submitLabel,
    required this.submitIcon,
    required this.amountHint,
    required this.descriptionLabel,
    required this.descriptionHint,
    required this.isDescriptionRequired,
    required this.documentType,
    required this.documentLabel,
    required this.successMessage,
    required this.onPost,
    super.key,
  });

  final String title;
  final String submitLabel;
  final IconData submitIcon;
  final String amountHint;
  final String descriptionLabel;
  final String descriptionHint;
  final bool isDescriptionRequired;
  final DocumentType documentType;
  final String documentLabel;
  final String successMessage;
  final Future<CashLedgerEntry> Function({
    required Money amount,
    required DateTime occurredAt,
    required String description,
    required PendingDocumentDraft? documentDraft,
    required bool adoptZeroOpeningIfMissing,
  })
  onPost;

  @override
  ConsumerState<CashOutflowFormScaffold> createState() =>
      _CashOutflowFormScaffoldState();
}

class _CashOutflowFormScaffoldState
    extends ConsumerState<CashOutflowFormScaffold> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  late DateTime _occurredAt;
  PendingDocumentDraft? _documentDraft;
  bool _isSaving = false;
  bool _didSave = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _occurredAt = ref.read(clockProvider).now();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _discardPendingDraftIfUnsaved() async {
    final draft = _documentDraft;
    if (_didSave || draft == null) return;
    try {
      final discard = await ref.read(discardTempDocumentUseCaseProvider.future);
      await discard(draft.tempFilePath);
    } catch (_) {
      // Best-effort cleanup of abandoned temporary draft.
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() => _formError = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final parsedAmount = Money.tryParse(_amountController.text);
    if (parsedAmount == null || !parsedAmount.isPositive) {
      setState(() => _formError = AppErrorMessages.amountMustBePositive);
      return;
    }

    await _executePost(amount: parsedAmount, adoptZeroOpeningIfMissing: false);
  }

  Future<void> _executePost({
    required Money amount,
    required bool adoptZeroOpeningIfMissing,
  }) async {
    setState(() => _isSaving = true);

    try {
      final created = await widget.onPost(
        amount: amount,
        occurredAt: _occurredAt,
        description: _descriptionController.text,
        documentDraft: _documentDraft,
        adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      );
      if (!mounted) return;
      _didSave = true;
      invalidateCashboxProviders(ref);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(widget.successMessage)));
      popCashboxScreen(context, created);
    } on ZeroOpeningConfirmationRequiredFailure {
      if (!mounted) return;
      setState(() => _isSaving = false);
      final confirmed = await ConfirmActionDialog.show(
        context,
        title: 'اعتماد رصيد افتتاحي صفري',
        message: AppErrorMessages.cashboxZeroOpeningConfirmation,
        confirmLabel: 'متابعة',
        cancelLabel: 'إلغاء',
      );
      if (!confirmed || !mounted) return;
      await _executePost(amount: amount, adoptZeroOpeningIfMissing: true);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _formError = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _formError = AppErrorMessages.transactionAborted;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final balanceAsync = ref.watch(cashBalanceProvider);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _discardPendingDraftIfUnsaved();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          leading: const CashboxBackButton(),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: AppSpacing.pagePadding,
            children: [
              AppCard(
                backgroundColor: AppColors.primarySurface,
                borderColor: const Color(0xFFBFDBFE),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.wallet,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      'رصيد الخزنة المتاح:',
                      style: AppTypography.titleSmall,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        balanceAsync.when(
                          data: (balance) => balance.format(),
                          loading: () => '...',
                          error: (_, _) => 'غير متاح',
                        ),
                        textAlign: TextAlign.end,
                        style: AppTypography.numericMedium.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_formError != null) ...[
                CashboxErrorBanner(message: _formError!),
                const SizedBox(height: AppSpacing.md),
              ],
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LabeledInputField(
                      key: const ValueKey<String>('cashbox-amount-field'),
                      label: 'المبلغ',
                      hintText: widget.amountHint,
                      unitLabel: Money.currencyCode,
                      isRequired: true,
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      enabled: !_isSaving,
                      validator: (value) {
                        final parsed = Money.tryParse(value ?? '');
                        if (parsed == null || !parsed.isPositive) {
                          return AppErrorMessages.amountMustBePositive;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    LabeledInputField(
                      key: const ValueKey<String>('cashbox-description-field'),
                      label: widget.descriptionLabel,
                      hintText: widget.descriptionHint,
                      isRequired: widget.isDescriptionRequired,
                      controller: _descriptionController,
                      maxLines: 2,
                      textInputAction: TextInputAction.done,
                      enabled: !_isSaving,
                      validator: (value) {
                        if (widget.isDescriptionRequired &&
                            (value == null || value.trim().isEmpty)) {
                          return CashboxValidationMessages
                              .emptyExpenseDescription;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    CashboxDateTimeField(
                      value: _occurredAt,
                      enabled: !_isSaving,
                      onChanged: (next) => setState(() => _occurredAt = next),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    DocumentAttachmentField(
                      documentType: widget.documentType,
                      label: widget.documentLabel,
                      draft: _documentDraft,
                      enabled: !_isSaving,
                      onChanged: (next) =>
                          setState(() => _documentDraft = next),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                key: const ValueKey<String>('cashbox-submit-button'),
                label: widget.submitLabel,
                icon: widget.submitIcon,
                isFullWidth: true,
                isLoading: _isSaving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
