import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/product_stock_summary.dart';
import '../providers/inventory_providers.dart';
import '../widgets/inventory_back_button.dart';
import '../widgets/stock_date_picker_field.dart';
import '../widgets/stock_product_picker_field.dart';

/// Form screen for recording a product's single opening stock balance
/// (`quantity >= 0`).
class StockOpeningScreen extends ConsumerStatefulWidget {
  const StockOpeningScreen({super.key, this.initialProductId});

  final int? initialProductId;

  @override
  ConsumerState<StockOpeningScreen> createState() => _StockOpeningScreenState();
}

class _StockOpeningScreenState extends ConsumerState<StockOpeningScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _quantityController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  int? _selectedProductId;
  late DateTime _occurredAt;
  bool _isSaving = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _selectedProductId = widget.initialProductId;
    _occurredAt = ref.read(clockProvider).now();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  ProductStockSummary? _findSelected(List<ProductStockSummary> products) {
    if (_selectedProductId == null) return null;
    for (final product in products) {
      if (product.productId == _selectedProductId) return product;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() {
      _formError = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final productId = _selectedProductId;
    if (productId == null) {
      setState(() {
        _formError = 'اختر المنتج.';
      });
      return;
    }

    final parsedQuantity = ScaledQuantity.tryParseDecimal(
      _quantityController.text,
    );
    if (parsedQuantity == null || parsedQuantity.isNegative) {
      setState(() {
        _formError = AppErrorMessages.quantityMustBeNonNegative;
      });
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final useCase = await ref.read(postOpeningBalanceUseCaseProvider.future);
      await useCase(
        productId: productId,
        quantity: parsedQuantity,
        occurredAt: _occurredAt,
        description: _descriptionController.text,
      );
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      invalidateInventoryProviders(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل الرصيد الافتتاحي بنجاح.')),
      );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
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
    final productsAsync = ref.watch(activeStockProductsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('رصيد افتتاحي'),
        leading: const InventoryBackButton(),
      ),
      body: productsAsync.when(
        loading: () => const Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.boxes,
            title: 'جاري تحميل المنتجات...',
          ),
        ),
        error: (error, _) => Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.alertTriangle,
            title: 'تعذر تحميل المنتجات',
            description: error is AppFailure
                ? error.message
                : AppErrorMessages.unexpected,
            actionLabel: 'إعادة المحاولة',
            actionIcon: LucideIcons.refreshCw,
            onAction: () => ref.invalidate(activeStockProductsProvider),
          ),
        ),
        data: (products) {
          if (products.isEmpty) {
            return const Padding(
              padding: AppSpacing.pagePadding,
              child: EmptyStateView(
                icon: LucideIcons.package,
                title: 'لا توجد منتجات نشطة',
                description: 'أضف منتجاً نشطاً أولاً لتسجيل رصيده الافتتاحي.',
              ),
            );
          }

          final selected = _findSelected(products);

          return Form(
            key: _formKey,
            child: ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                if (_formError != null) ...[
                  AppCard(
                    backgroundColor: AppColors.errorSurface,
                    borderColor: AppColors.error,
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          LucideIcons.alertTriangle,
                          size: 18,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _formError!,
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      StockProductPickerField(
                        products: products,
                        selectedProductId: _selectedProductId,
                        showBalance: false,
                        showOpeningStatus: true,
                        allowFilterWithoutOpening: true,
                        validator: (value) {
                          if (value == null) {
                            return 'اختر المنتج.';
                          }
                          return null;
                        },
                        onSelected: (chosen) {
                          setState(() {
                            _selectedProductId = chosen.productId;
                            _formError = null;
                          });
                        },
                      ),
                      if (selected != null && selected.hasOpeningBalance) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppCard(
                          backgroundColor: AppColors.warningSurface,
                          borderColor: AppColors.warning,
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                LucideIcons.alertTriangle,
                                size: 18,
                                color: AppColors.warning,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  AppErrorMessages.duplicateProductOpening,
                                  style: AppTypography.bodyMedium.copyWith(
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      LabeledInputField(
                        key: const Key('opening_quantity_field'),
                        label: 'الكمية الافتتاحية',
                        hintText: 'مثال: 10 أو 0',
                        isRequired: true,
                        unitLabel: selected?.unitName,
                        controller: _quantityController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        validator: (value) {
                          final parsed = ScaledQuantity.tryParseDecimal(
                            value ?? '',
                          );
                          if (parsed == null || parsed.isNegative) {
                            return AppErrorMessages.quantityMustBeNonNegative;
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      StockDatePickerField(
                        selectedDate: _occurredAt,
                        onChanged: (next) {
                          setState(() {
                            _occurredAt = next;
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      LabeledInputField(
                        key: const Key('opening_description_field'),
                        label: 'ملاحظة / وصف (اختياري)',
                        hintText: 'مثال: جرد بداية المدة',
                        controller: _descriptionController,
                        maxLines: 2,
                        textInputAction: TextInputAction.done,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'حفظ الرصيد الافتتاحي',
                  icon: LucideIcons.check,
                  isFullWidth: true,
                  isLoading: _isSaving,
                  onPressed: _submit,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
