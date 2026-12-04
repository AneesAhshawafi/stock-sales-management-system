import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../providers/cashbox_providers.dart';
import '../widgets/cashbox_back_button.dart';
import '../widgets/cashbox_date_time_field.dart';
import '../widgets/cashbox_error_banner.dart';

/// Screen for recording the single cashbox opening balance (`amount >= 0`).
class CashOpeningScreen extends ConsumerStatefulWidget {
  const CashOpeningScreen({super.key});

  @override
  ConsumerState<CashOpeningScreen> createState() => _CashOpeningScreenState();
}

class _CashOpeningScreenState extends ConsumerState<CashOpeningScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  late DateTime _occurredAt;
  bool _isSaving = false;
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

  Future<void> _submit() async {
    if (_isSaving) return;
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
      final postOpening = await ref.read(
        postCashOpeningBalanceUseCaseProvider.future,
      );
      final entry = await postOpening(
        amount: parsedAmount,
        occurredAt: _occurredAt,
        description: _descriptionController.text,
      );
      if (!mounted) return;
      invalidateCashboxProviders(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل الرصيد الافتتاحي للخزنة.')),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('الرصيد الافتتاحي للخزنة'),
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
                    key: const ValueKey<String>('cashbox-opening-amount-field'),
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
              label: 'حفظ الرصيد الافتتاحي',
              icon: LucideIcons.check,
              isFullWidth: true,
              isLoading: _isSaving,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
