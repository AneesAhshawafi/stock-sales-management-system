import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/cash_ledger_entry.dart';
import '../providers/cashbox_providers.dart';
import '../widgets/cashbox_back_button.dart';
import '../widgets/cashbox_date_time_field.dart';
import '../widgets/cashbox_error_banner.dart';

/// Screen for recording or editing the single cashbox opening balance
/// (`amount >= 0`).
class CashOpeningScreen extends ConsumerStatefulWidget {
  const CashOpeningScreen({super.key, this.editTransactionId});

  final int? editTransactionId;

  @override
  ConsumerState<CashOpeningScreen> createState() => _CashOpeningScreenState();
}

class _CashOpeningScreenState extends ConsumerState<CashOpeningScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  late DateTime _occurredAt;
  bool _isLoadingExisting = false;
  bool _isSaving = false;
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
    }
  }

  Future<void> _loadExisting() async {
    try {
      final getDetails = await ref.read(
        getCashTransactionDetailsUseCaseProvider.future,
      );
      final entry = await getDetails(widget.editTransactionId!);
      if (!mounted) return;
      if (entry == null) {
        setState(() {
          _isLoadingExisting = false;
          _formError = const NotFoundFailure().message;
        });
        return;
      }
      setState(() {
        _amountController.text = entry.amount.minorAmount.toString();
        _descriptionController.text = entry.description ?? '';
        _occurredAt = entry.occurredAt;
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
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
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

    final parsedAmount = Money.tryParse(_amountController.text);
    if (parsedAmount == null || !parsedAmount.isNonNegative) {
      setState(() => _formError = AppErrorMessages.amountMustBeNonNegative);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final CashLedgerEntry entry;
      if (_isEditMode) {
        final updateOpening = await ref.read(
          updateCashTransactionUseCaseProvider.future,
        );
        entry = await updateOpening(
          transactionId: widget.editTransactionId!,
          amount: parsedAmount,
          occurredAt: _occurredAt,
          description: _descriptionController.text,
        );
      } else {
        final postOpening = await ref.read(
          postCashOpeningBalanceUseCaseProvider.future,
        );
        entry = await postOpening(
          amount: parsedAmount,
          occurredAt: _occurredAt,
          description: _descriptionController.text,
        );
      }
      if (!mounted) return;
      invalidateCashboxProviders(ref);
      AppSnackBarFeedback.showSuccess(
        context,
        _isEditMode
            ? 'تم تعديل الرصيد الافتتاحي للخزنة.'
            : 'تم تسجيل الرصيد الافتتاحي للخزنة.',
      );
      popCashboxScreen(context, entry);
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
    return AsyncOperationOverlay(
      isBusy: _isSaving || _isLoadingExisting,
      busyLabel: _isLoadingExisting
          ? 'جاري تحميل الرصيد الافتتاحي...'
          : 'جاري حفظ الرصيد الافتتاحي...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isEditMode
                ? 'تعديل الرصيد الافتتاحي للخزنة'
                : 'الرصيد الافتتاحي للخزنة',
          ),
          leading: const CashboxBackButton(),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        LucideIcons.wallet,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'يُسجل الرصيد الافتتاحي للخزنة مرة واحدة فقط، ويُسمح بإدخال صفر أو مبلغ موجب.',
                        style: AppTypography.bodyMedium,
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
                      key: const ValueKey<String>(
                        'cashbox-opening-amount-field',
                      ),
                      label: 'المبلغ الافتتاحي',
                      hintText: 'مثال: 50000',
                      unitLabel: Money.currencyCode,
                      isRequired: true,
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      enabled: !_isSaving,
                      validator: (value) {
                        final parsed = Money.tryParse(value ?? '');
                        if (parsed == null || !parsed.isNonNegative) {
                          return AppErrorMessages.amountMustBeNonNegative;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    LabeledInputField(
                      key: const ValueKey<String>(
                        'cashbox-opening-description-field',
                      ),
                      label: 'الوصف (اختياري)',
                      hintText: 'مثال: رصيد بداية الفترة النقدي',
                      controller: _descriptionController,
                      maxLines: 2,
                      textInputAction: TextInputAction.done,
                      enabled: !_isSaving,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    CashboxDateTimeField(
                      value: _occurredAt,
                      enabled: !_isSaving,
                      onChanged: (next) => setState(() => _occurredAt = next),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                key: const ValueKey<String>('cashbox-opening-submit-button'),
                label: _isEditMode ? 'حفظ التعديلات' : 'حفظ الرصيد الافتتاحي',
                icon: LucideIcons.check,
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
