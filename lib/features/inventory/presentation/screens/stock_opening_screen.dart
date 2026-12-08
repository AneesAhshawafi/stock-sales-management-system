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
import '../../domain/entities/stock_movement_line_input.dart';
import '../../domain/entities/warehouse.dart';
import '../providers/inventory_providers.dart';
import '../widgets/inventory_back_button.dart';
import '../widgets/stock_date_picker_field.dart';
import '../widgets/stock_movement_form_helper.dart';
import '../widgets/stock_product_picker_field.dart';
import '../widgets/warehouse_picker_field.dart';

/// Records or edits a product's opening stock balance (`quantity >= 0`) for a
/// specific warehouse.
class StockOpeningScreen extends ConsumerStatefulWidget {
  const StockOpeningScreen({
    super.key,
    this.initialProductId,
    this.editMovementId,
  });

  final int? initialProductId;
  final int? editMovementId;

  @override
  ConsumerState<StockOpeningScreen> createState() => _StockOpeningScreenState();
}

class _StockOpeningScreenState extends ConsumerState<StockOpeningScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _quantityController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  int _warehouseId = 1;
  int? _selectedProductId;
  int? _originalProductId;
  int? _originalWarehouseId;
  late DateTime _occurredAt;
  bool _isLoadingExisting = false;
  bool _isSaving = false;
  String? _formError;

  bool get _isEditMode => widget.editMovementId != null;

  @override
  void initState() {
    super.initState();
    _warehouseId = ref.read(selectedInventoryWarehouseIdProvider);
    _selectedProductId = widget.initialProductId;
    _occurredAt = StockMovementFormHelper.initialOperationDate(ref);
    if (_isEditMode) {
      _isLoadingExisting = true;
      Future<void>.microtask(_loadExistingMovement);
    }
  }

  Future<void> _loadExistingMovement() async {
    try {
      final getDetails = await ref.read(
        getStockMovementDetailsUseCaseProvider.future,
      );
      final entry = await getDetails(widget.editMovementId!);
      if (!mounted) return;
      if (entry == null) {
        setState(() {
          _isLoadingExisting = false;
          _formError = const NotFoundFailure().message;
        });
        return;
      }
      final firstLine = entry.lines.isEmpty ? null : entry.lines.first;
      setState(() {
        _warehouseId = entry.warehouseId;
        _originalWarehouseId = entry.warehouseId;
        _selectedProductId = firstLine?.productId;
        _originalProductId = firstLine?.productId;
        _quantityController.text = firstLine?.quantity.toDisplayString() ?? '0';
        _occurredAt = entry.occurredAt;
        _descriptionController.text = entry.description ?? '';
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
    _quantityController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  ProductStockSummary? _findSelected(List<ProductStockSummary> products) {
    final targetId = _selectedProductId;
    if (targetId == null) return null;
    for (final product in products) {
      if (product.productId == targetId) return product;
    }
    return null;
  }

  Future<void> _pickDate() async {
    final next = await StockMovementFormHelper.pickDate(
      context: context,
      ref: ref,
      current: _occurredAt,
    );
    if (next == null || !mounted) return;
    setState(() => _occurredAt = next);
  }

  Future<void> _submit() async {
    if (_isSaving || _isLoadingExisting) return;
    setState(() => _formError = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final productId = _selectedProductId;
    final parsedQuantity = ScaledQuantity.tryParseDecimal(
      _quantityController.text,
    );
    if (productId == null || parsedQuantity == null) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      if (_isEditMode) {
        final useCase = await ref.read(
          updateStockMovementUseCaseProvider.future,
        );
        await useCase(
          movementId: widget.editMovementId!,
          warehouseId: _warehouseId,
          lines: <StockMovementLineInput>[
            StockMovementLineInput(
              productId: productId,
              quantity: parsedQuantity,
            ),
          ],
          occurredAt: _occurredAt,
          description: _descriptionController.text,
        );
      } else {
        final useCase = await ref.read(
          postOpeningBalanceUseCaseProvider.future,
        );
        await useCase(
          productId: productId,
          quantity: parsedQuantity,
          occurredAt: _occurredAt,
          warehouseId: _warehouseId,
          description: _descriptionController.text,
        );
      }

      if (!mounted) return;
      setState(() => _isSaving = false);
      invalidateInventoryProviders(ref);
      AppSnackBarFeedback.showSuccess(
        context,
        _isEditMode
            ? 'تم تعديل الرصيد الافتتاحي بنجاح.'
            : 'تم تسجيل الرصيد الافتتاحي بنجاح.',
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
    final warehousesAsync = ref.watch(inventoryWarehousesProvider);
    final warehouses =
        warehousesAsync.value ??
        <Warehouse>[
          Warehouse(
            id: 1,
            name: 'المخزن الرئيسي',
            isDefault: true,
            isActive: true,
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ];
    final productsAsync = ref.watch(
      warehouseStockProductsProvider(_warehouseId),
    );

    return AsyncOperationOverlay(
      isBusy: _isSaving || _isLoadingExisting,
      busyLabel: _isLoadingExisting
          ? 'جاري تحميل بيانات الرصيد...'
          : 'جاري حفظ الرصيد الافتتاحي...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditMode ? 'تعديل الرصيد الافتتاحي' : 'رصيد افتتاحي'),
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
              onAction: () =>
                  ref.invalidate(warehouseStockProductsProvider(_warehouseId)),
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
            final isDuplicateForSlot =
                selected != null &&
                selected.hasOpeningBalance &&
                (!_isEditMode ||
                    selected.productId != _originalProductId ||
                    _warehouseId != _originalWarehouseId);

            return Form(
              key: _formKey,
              child: ListView(
                padding: AppSpacing.pagePadding,
                children: <Widget>[
                  OperationDateReminderBanner(
                    selectedDate: _occurredAt,
                    onPickDate: _pickDate,
                    onResetToToday: () {
                      setState(
                        () => _occurredAt = ref.read(clockProvider).now(),
                      );
                    },
                  ),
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
                        WarehousePickerField(
                          warehouses: warehouses,
                          selectedWarehouseId: _warehouseId,
                          onChanged: (nextId) {
                            if (nextId == null) return;
                            setState(() {
                              _warehouseId = nextId;
                              _formError = null;
                            });
                          },
                        ),
                        const SizedBox(height: AppSpacing.lg),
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
                        if (isDuplicateForSlot) ...[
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
                    label: _isEditMode
                        ? 'حفظ التعديلات'
                        : 'حفظ الرصيد الافتتاحي',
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
      ),
    );
  }
}
