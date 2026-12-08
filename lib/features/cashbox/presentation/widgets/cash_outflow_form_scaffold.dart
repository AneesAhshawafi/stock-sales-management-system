import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';

import '../../domain/entities/cash_ledger_entry.dart';
import '../../domain/entities/cash_outflow_batch_item_input.dart';
import '../../domain/entities/cashbox_validation_messages.dart';
import '../providers/cashbox_providers.dart';
import 'cashbox_back_button.dart';
import 'cashbox_date_time_field.dart';
import 'cashbox_error_banner.dart';

/// Mutable UI row state for building single or batch cashbox outflows.
class _EditableCashOutflowItem {
  _EditableCashOutflowItem({
    String initialAmountText = '',
    String initialDescriptionText = '',
  }) : amountController = TextEditingController(text: initialAmountText),
       descriptionController = TextEditingController(
         text: initialDescriptionText,
       );

  final TextEditingController amountController;
  final TextEditingController descriptionController;
  List<PendingDocumentDraft> drafts = const <PendingDocumentDraft>[];

  void dispose() {
    amountController.dispose();
    descriptionController.dispose();
  }
}

/// Shared form scaffold for cashbox outflow operations (`CashExpenseScreen`
/// and `BankDepositScreen`), supporting batch creation in one step, multi-image
/// attachments per item, central working date + reminder, and direct edit mode.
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
    this.editTransactionId,
    this.editTitle,
    this.addItemLabel = 'إضافة عملية أخرى',
    this.itemPrefixLabel = 'عملية',
    this.onPostBatch,
    this.onLoadExisting,
    this.onUpdate,
  });

  final int? editTransactionId;
  final String title;
  final String? editTitle;
  final String submitLabel;
  final IconData submitIcon;
  final String amountHint;
  final String descriptionLabel;
  final String descriptionHint;
  final bool isDescriptionRequired;
  final DocumentType documentType;
  final String documentLabel;
  final String successMessage;
  final String addItemLabel;
  final String itemPrefixLabel;

  final Future<CashLedgerEntry> Function({
    required Money amount,
    required DateTime occurredAt,
    required String description,
    required List<PendingDocumentDraft> documentDrafts,
    required bool adoptZeroOpeningIfMissing,
  })
  onPost;

  final Future<List<CashLedgerEntry>> Function({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
  })?
  onPostBatch;

  final Future<CashLedgerEntry?> Function(int transactionId)? onLoadExisting;

  final Future<CashLedgerEntry> Function({
    required int transactionId,
    required Money amount,
    required DateTime occurredAt,
    required String description,
    required List<PendingDocumentDraft> addedDocuments,
    required List<int> removedDocumentIds,
  })?
  onUpdate;

  @override
  ConsumerState<CashOutflowFormScaffold> createState() =>
      _CashOutflowFormScaffoldState();
}

class _CashOutflowFormScaffoldState
    extends ConsumerState<CashOutflowFormScaffold> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();
  final List<_EditableCashOutflowItem> _items = <_EditableCashOutflowItem>[];

  late DateTime _occurredAt;
  List<DocumentAttachment> _existingAttachments = const <DocumentAttachment>[];
  final Set<int> _removedAttachmentIds = <int>{};

  bool _isLoadingExisting = false;
  bool _isSaving = false;
  bool _didSave = false;
  String? _formError;

  bool get _isEditMode => widget.editTransactionId != null;

  @override
  void initState() {
    super.initState();
    _occurredAt = ref
        .read(centralWorkingDateProvider.notifier)
        .effectiveDateTime();
    if (_isEditMode) {
      _isLoadingExisting = true;
      Future<void>.microtask(_loadExisting);
    } else {
      _items.add(_EditableCashOutflowItem());
    }
  }

  Future<void> _loadExisting() async {
    try {
      final loader = widget.onLoadExisting;
      final entry = loader == null
          ? null
          : await loader(widget.editTransactionId!);
      if (!mounted) return;
      if (entry == null) {
        setState(() {
          _isLoadingExisting = false;
          _formError = const NotFoundFailure().message;
        });
        return;
      }
      setState(() {
        _occurredAt = entry.occurredAt;
        _existingAttachments = entry.effectiveAttachments;
        for (final item in _items) {
          item.dispose();
        }
        _items
          ..clear()
          ..add(
            _EditableCashOutflowItem(
              initialAmountText: entry.amount.minorAmount.toString(),
              initialDescriptionText: entry.description ?? '',
            ),
          );
        _isLoadingExisting = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingExisting = false;
        _formError = error is AppFailure
            ? error.message
            : AppErrorMessages.unexpected;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _discardPendingDraftsIfUnsaved() async {
    if (_didSave) return;
    final allDrafts = _items.expand((item) => item.drafts).toList();
    if (allDrafts.isEmpty) return;
    try {
      final discard = await ref.read(discardTempDocumentUseCaseProvider.future);
      for (final draft in allDrafts) {
        await discard(draft.tempFilePath);
      }
    } catch (_) {
      // Best-effort cleanup of abandoned temporary drafts.
    }
  }

  Future<void> _pickBannerDate() async {
    final now = ref.read(clockProvider).now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt.toLocal(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null || !mounted) return;
    setState(() => _occurredAt = IsoDate.combineLocalDateWithTime(picked, now));
  }

  Future<void> _submit() async {
    if (_isSaving || _isLoadingExisting) return;
    setState(() => _formError = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final parsedItems = <CashOutflowBatchItemInput>[];
    for (final item in _items) {
      final parsedAmount = Money.tryParse(item.amountController.text);
      if (parsedAmount == null || !parsedAmount.isPositive) {
        setState(() => _formError = AppErrorMessages.amountMustBePositive);
        return;
      }
      parsedItems.add(
        CashOutflowBatchItemInput(
          amount: parsedAmount,
          description: item.descriptionController.text,
          documentDrafts: item.drafts,
        ),
      );
    }

    if (parsedItems.isEmpty) return;

    await _executePost(items: parsedItems, adoptZeroOpeningIfMissing: false);
  }

  Future<void> _executePost({
    required List<CashOutflowBatchItemInput> items,
    required bool adoptZeroOpeningIfMissing,
  }) async {
    setState(() => _isSaving = true);

    try {
      final Object result;
      if (_isEditMode && widget.onUpdate != null) {
        final single = items.first;
        result = await widget.onUpdate!(
          transactionId: widget.editTransactionId!,
          amount: single.amount,
          occurredAt: _occurredAt,
          description: single.description ?? '',
          addedDocuments: single.documentDrafts,
          removedDocumentIds: _removedAttachmentIds.toList(growable: false),
        );
      } else if (items.length > 1 && widget.onPostBatch != null) {
        result = await widget.onPostBatch!(
          items: items,
          occurredAt: _occurredAt,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        );
      } else {
        final single = items.first;
        result = await widget.onPost(
          amount: single.amount,
          occurredAt: _occurredAt,
          description: single.description ?? '',
          documentDrafts: single.documentDrafts,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        );
      }

      if (!mounted) return;
      _didSave = true;
      invalidateCashboxProviders(ref);
      final feedbackMsg = _isEditMode
          ? 'تم تعديل العملية بنجاح.'
          : (items.length > 1
                ? 'تم اعتماد ${items.length} عمليات بنجاح.'
                : widget.successMessage);
      AppSnackBarFeedback.showSuccess(context, feedbackMsg);
      popCashboxScreen(context, result);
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
      await _executePost(items: items, adoptZeroOpeningIfMissing: true);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _formError = failure.message;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _formError = AppErrorMessages.transactionAborted;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final balanceAsync = ref.watch(cashBalanceProvider);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _discardPendingDraftsIfUnsaved();
        }
      },
      child: AsyncOperationOverlay(
        isBusy: _isSaving || _isLoadingExisting,
        busyLabel: _isLoadingExisting
            ? 'جاري تحميل بيانات العملية...'
            : 'جاري حفظ العملية...',
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              _isEditMode ? (widget.editTitle ?? widget.title) : widget.title,
            ),
            leading: const CashboxBackButton(),
          ),
          body: Form(
            key: _formKey,
            child: ListView(
              controller: _scrollController,
              padding: AppSpacing.pagePadding,
              children: [
                OperationDateReminderBanner(
                  selectedDate: _occurredAt,
                  onPickDate: _pickBannerDate,
                  onResetToToday: () {
                    setState(() => _occurredAt = ref.read(clockProvider).now());
                  },
                ),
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
                  child: CashboxDateTimeField(
                    value: _occurredAt,
                    enabled: !_isSaving,
                    onChanged: (next) => setState(() => _occurredAt = next),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < _items.length; i++) ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_items.length > 1) ...[
                          Row(
                            children: [
                              Text(
                                '${widget.itemPrefixLabel} #${i + 1}',
                                style: AppTypography.titleSmall,
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'حذف البند',
                                onPressed: _isSaving
                                    ? null
                                    : () {
                                        setState(() {
                                          final removed = _items.removeAt(i);
                                          removed.dispose();
                                        });
                                      },
                                icon: const Icon(
                                  LucideIcons.trash2,
                                  size: 18,
                                  color: AppColors.error,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        LabeledInputField(
                          key: i == 0
                              ? const ValueKey<String>('cashbox-amount-field')
                              : ValueKey<String>('cashbox-amount-field-$i'),
                          label: 'المبلغ',
                          hintText: widget.amountHint,
                          unitLabel: Money.currencyCode,
                          isRequired: true,
                          controller: _items[i].amountController,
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
                          key: i == 0
                              ? const ValueKey<String>(
                                  'cashbox-description-field',
                                )
                              : ValueKey<String>(
                                  'cashbox-description-field-$i',
                                ),
                          label: widget.descriptionLabel,
                          hintText: widget.descriptionHint,
                          isRequired: widget.isDescriptionRequired,
                          controller: _items[i].descriptionController,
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
                        MultiDocumentAttachmentField(
                          documentType: widget.documentType,
                          label: widget.documentLabel,
                          drafts: _items[i].drafts,
                          existingAttachments: _isEditMode && i == 0
                              ? _existingAttachments
                              : const <DocumentAttachment>[],
                          removedAttachmentIds: _isEditMode && i == 0
                              ? _removedAttachmentIds
                              : const <int>{},
                          enabled: !_isSaving,
                          onDraftsChanged: (next) =>
                              setState(() => _items[i].drafts = next),
                          onToggleRemoveExisting: _isEditMode && i == 0
                              ? (docId) {
                                  setState(() {
                                    if (!_removedAttachmentIds.remove(docId)) {
                                      _removedAttachmentIds.add(docId);
                                    }
                                  });
                                }
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (!_isEditMode && widget.onPostBatch != null) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SecondaryButton(
                      key: const ValueKey<String>('cashbox-add-batch-item'),
                      label: widget.addItemLabel,
                      icon: LucideIcons.plus,
                      onPressed: _isSaving
                          ? null
                          : () => setState(
                              () => _items.add(_EditableCashOutflowItem()),
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ] else
                  const SizedBox(height: AppSpacing.sm),
                PrimaryButton(
                  key: const ValueKey<String>('cashbox-submit-button'),
                  label: _isEditMode
                      ? 'حفظ التعديلات'
                      : (_items.length > 1
                            ? 'اعتماد (${_items.length}) عمليات'
                            : widget.submitLabel),
                  icon: widget.submitIcon,
                  isFullWidth: true,
                  isLoading: _isSaving,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
