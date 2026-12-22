import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/product.dart';
import '../../domain/entities/product_type.dart';
import '../../domain/entities/unit_of_measure.dart';
import '../products_units_routes.dart';
import '../providers/products_providers.dart';
import '../providers/units_providers.dart';
import '../widgets/products_units_back_button.dart';

/// Product creation and edit screen (`/products/new` and `/products/:id/edit`).
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});

  /// Non-null when editing an existing product.
  final int? productId;

  bool get isEditing => productId != null;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _sellingPriceController = TextEditingController();
  final TextEditingController _thresholdController = TextEditingController();

  ProductType _selectedType = ProductType.saleable;
  int? _selectedUnitId;
  int? _selectedParentProductId;
  String? _selectedParentProductName;
  bool _isActive = true;
  bool _initialized = false;
  bool _isSaving = false;
  String? _formError;

  @override
  void dispose() {
    _nameController.dispose();
    _sellingPriceController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  void _initializeIfReady({
    required List<UnitOfMeasure> allUnits,
    Product? existingProduct,
  }) {
    if (_initialized) return;

    if (existingProduct != null) {
      _nameController.text = existingProduct.name;
      _selectedType = existingProduct.productType;
      _selectedUnitId = existingProduct.unitId;
      _selectedParentProductId = existingProduct.parentProductId;
      _selectedParentProductName = existingProduct.parentProductName;
      _sellingPriceController.text =
          existingProduct.productType == ProductType.saleable &&
              existingProduct.sellingPrice != null
          ? existingProduct.sellingPrice!.minorAmount.toString()
          : '';
      _thresholdController.text =
          existingProduct.lowStockThreshold?.toDisplayString() ?? '';
      _isActive = existingProduct.isActive;
    } else {
      final activeUnits = allUnits.where((u) => u.isActive).toList();
      _selectedUnitId = activeUnits.isNotEmpty ? activeUnits.first.id : null;
    }
    _initialized = true;
  }

  void _onTypeChanged(ProductType type) {
    if (_selectedType == type) return;
    if (_selectedParentProductId != null && type != ProductType.saleable) {
      return;
    }
    setState(() {
      _selectedType = type;
      _formError = null;
      if (type == ProductType.consumable) {
        _sellingPriceController.clear();
      }
    });
  }

  void _onParentProductChanged(int? parentId, List<Product> parentCandidates) {
    setState(() {
      _formError = null;
      _selectedParentProductId = parentId;
      if (parentId != null) {
        final parent = parentCandidates
            .where((p) => p.id == parentId)
            .firstOrNull;
        _selectedParentProductName = parent?.name;
        _selectedType = ProductType.saleable;
        if (parent != null) {
          _selectedUnitId = parent.unitId;
        }
        _thresholdController.clear();
      } else {
        _selectedParentProductName = null;
      }
    });
  }

  Future<void> _openUnitsManager() async {
    await context.push(ProductsUnitsRoutes.units);
    if (!mounted) return;
    ref.invalidate(unitsListProvider);
    ref.invalidate(activeUnitsProvider);
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() {
      _formError = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final Money? sellingPrice;
    if (_selectedType == ProductType.consumable) {
      sellingPrice = null;
    } else {
      final priceText = _sellingPriceController.text.trim();
      sellingPrice = priceText.isEmpty ? null : Money.tryParse(priceText);
    }

    final thresholdText = _thresholdController.text.trim();
    final ScaledQuantity? threshold = thresholdText.isEmpty
        ? null
        : ScaledQuantity.tryParseDecimal(thresholdText);

    setState(() {
      _isSaving = true;
    });

    try {
      final saveUseCase = await ref.read(saveProductUseCaseProvider.future);
      final saved = await saveUseCase(
        id: widget.productId,
        name: _nameController.text,
        productType: _selectedType,
        unitId: _selectedUnitId,
        sellingPrice: sellingPrice,
        lowStockThreshold: _selectedParentProductId == null ? threshold : null,
        parentProductId: _selectedParentProductId,
        isActive: _isActive,
      );
      if (!mounted) return;
      ref.invalidate(productsListProvider);
      if (widget.productId != null) {
        ref.invalidate(productDetailProvider(widget.productId!));
      }
      ref.read(catalogVersionProvider.notifier).bump();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isEditing
                ? 'تم تحديث بيانات المنتج "${saved.name}".'
                : 'تمت إضافة المنتج "${saved.name}".',
          ),
        ),
      );
      if (context.canPop()) {
        context.pop(saved);
      } else {
        context.go(ProductsUnitsRoutes.products);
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
    final unitsAsync = ref.watch(unitsListProvider);
    final parentCandidatesAsync = ref.watch(parentCandidateProductsProvider);
    final productAsync = widget.isEditing
        ? ref.watch(productDetailProvider(widget.productId!))
        : const AsyncValue<Product?>.data(null);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'تعديل منتج' : 'إضافة منتج'),
        leading: const ProductsUnitsBackButton(),
      ),
      body: unitsAsync.when(
        loading: () => const Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.package,
            title: 'جاري تحميل بيانات النموذج...',
          ),
        ),
        error: (error, _) => Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.alertTriangle,
            title: 'تعذر تحميل وحدات القياس',
            description: error is AppFailure
                ? error.message
                : AppErrorMessages.unexpected,
            actionLabel: 'إعادة المحاولة',
            actionIcon: LucideIcons.refreshCw,
            onAction: () => ref.invalidate(unitsListProvider),
          ),
        ),
        data: (allUnits) {
          return productAsync.when(
            loading: () => const Padding(
              padding: AppSpacing.pagePadding,
              child: EmptyStateView(
                icon: LucideIcons.package,
                title: 'جاري تحميل بيانات المنتج...',
              ),
            ),
            error: (error, _) => Padding(
              padding: AppSpacing.pagePadding,
              child: EmptyStateView(
                icon: LucideIcons.alertTriangle,
                title: 'تعذر تحميل بيانات المنتج',
                description: error is AppFailure
                    ? error.message
                    : AppErrorMessages.unexpected,
                actionLabel: 'إعادة المحاولة',
                actionIcon: LucideIcons.refreshCw,
                onAction: () =>
                    ref.invalidate(productDetailProvider(widget.productId!)),
              ),
            ),
            data: (existingProduct) {
              if (widget.isEditing && existingProduct == null) {
                return Padding(
                  padding: AppSpacing.pagePadding,
                  child: EmptyStateView(
                    icon: LucideIcons.package,
                    title: 'المنتج غير موجود',
                    description: AppErrorMessages.recordNotFound,
                    actionLabel: 'العودة للمنتجات',
                    actionIcon: LucideIcons.arrowRight,
                    onAction: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(ProductsUnitsRoutes.products);
                      }
                    },
                  ),
                );
              }

              _initializeIfReady(
                allUnits: allUnits,
                existingProduct: existingProduct,
              );

              final activeUnits = allUnits.where((u) => u.isActive).toList();
              final dropdownUnits = <UnitOfMeasure>[...activeUnits];
              if (existingProduct != null &&
                  !dropdownUnits.any((u) => u.id == existingProduct.unitId)) {
                final existingUnit = allUnits
                    .where((u) => u.id == existingProduct.unitId)
                    .firstOrNull;
                if (existingUnit != null) {
                  dropdownUnits.add(existingUnit);
                }
              }

              final effectiveSelectedUnitId =
                  dropdownUnits.any((u) => u.id == _selectedUnitId)
                  ? _selectedUnitId
                  : null;
              final selectedUnit = dropdownUnits
                  .where((u) => u.id == effectiveSelectedUnitId)
                  .firstOrNull;

              final rawParentCandidates =
                  parentCandidatesAsync.value ?? const <Product>[];
              final parentCandidates = rawParentCandidates
                  .where((p) => p.id != widget.productId && !p.isVariant)
                  .toList(growable: true);
              if (_selectedParentProductId != null &&
                  !parentCandidates.any(
                    (p) => p.id == _selectedParentProductId,
                  )) {
                parentCandidates.add(
                  Product(
                    id: _selectedParentProductId!,
                    name:
                        _selectedParentProductName ??
                        'منتج #$_selectedParentProductId',
                    productType: ProductType.saleable,
                    unitId: effectiveSelectedUnitId ?? 1,
                    isActive: false,
                    createdAt: DateTime(2026),
                    updatedAt: DateTime(2026),
                  ),
                );
              }
              final effectiveSelectedParentId =
                  parentCandidates.any((p) => p.id == _selectedParentProductId)
                  ? _selectedParentProductId
                  : null;
              final isVariantSelected = effectiveSelectedParentId != null;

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
                          LabeledInputField(
                            label: 'اسم المنتج',
                            hintText: 'مثال: سكر أبيض 50 كجم',
                            isRequired: true,
                            controller: _nameController,
                            textInputAction: TextInputAction.next,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return AppErrorMessages.emptyProductName;
                              }
                              return null;
                            },
                          ),
                          if (parentCandidates.isNotEmpty ||
                              isVariantSelected) ...[
                            const SizedBox(height: AppSpacing.lg),
                            _FieldLabel(
                              label: 'المنتج الأب (اختياري - لصنف فرعي)',
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            DropdownButtonFormField<int?>(
                              key: const Key('parent-product-dropdown'),
                              initialValue: effectiveSelectedParentId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                hintText: 'بدون (منتج عام / مستقل)',
                                helperText: 'عند ربطه بمنتج أب، يُخصم الرصيد من الأب تلقائياً عند البيع أو التصريف.',
                                helperMaxLines: 2,
                              ),
                              items: <DropdownMenuItem<int?>>[
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('بدون (منتج عام / مستقل)'),
                                ),
                                for (final parent in parentCandidates)
                                  DropdownMenuItem<int?>(
                                    value: parent.id,
                                    child: Text(
                                      parent.isActive
                                          ? parent.name
                                          : '${parent.name} (معطل)',
                                      style: AppTypography.bodyLarge,
                                    ),
                                  ),
                              ],
                              onChanged: (value) => _onParentProductChanged(
                                value,
                                parentCandidates,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          _FieldLabel(label: 'نوع المنتج', isRequired: true),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: _ProductTypeOption(
                                  type: ProductType.saleable,
                                  icon: LucideIcons.shoppingCart,
                                  selected:
                                      _selectedType == ProductType.saleable,
                                  onTap: () =>
                                      _onTypeChanged(ProductType.saleable),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _ProductTypeOption(
                                  type: ProductType.consumable,
                                  icon: LucideIcons.package,
                                  selected:
                                      _selectedType == ProductType.consumable,
                                  onTap: isVariantSelected
                                      ? () {}
                                      : () => _onTypeChanged(
                                          ProductType.consumable,
                                        ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          _FieldLabel(label: 'وحدة القياس', isRequired: true),
                          const SizedBox(height: AppSpacing.sm),
                          if (dropdownUnits.isEmpty)
                            AppCard(
                              backgroundColor: AppColors.warningSurface,
                              borderColor: AppColors.warning,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'لا توجد وحدات قياس نشطة حالياً. أضف وحدة قياس أولاً.',
                                    style: AppTypography.bodyMedium,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  SecondaryButton(
                                    label: 'إدارة وحدات القياس',
                                    icon: LucideIcons.ruler,
                                    onPressed: _openUnitsManager,
                                  ),
                                ],
                              ),
                            )
                          else
                            DropdownButtonFormField<int>(
                              initialValue: effectiveSelectedUnitId,
                              decoration: const InputDecoration(
                                hintText: 'اختر وحدة القياس',
                              ),
                              items: dropdownUnits
                                  .map(
                                    (unit) => DropdownMenuItem<int>(
                                      value: unit.id,
                                      child: Text(
                                        unit.isActive
                                            ? unit.name
                                            : '${unit.name} (معطلة)',
                                        style: AppTypography.bodyLarge,
                                      ),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: isVariantSelected
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _selectedUnitId = value;
                                      });
                                    },
                              validator: (value) {
                                if (value == null) {
                                  return AppErrorMessages.unitRequired;
                                }
                                return null;
                              },
                            ),
                          if (_selectedType == ProductType.saleable) ...[
                            const SizedBox(height: AppSpacing.lg),
                            LabeledInputField(
                              key: const ValueKey<String>(
                                'selling-price-field',
                              ),
                              label: 'سعر البيع (اختياري)',
                              hintText: 'مثال: 1500',
                              unitLabel: Money.currencyCode,
                              controller: _sellingPriceController,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              validator: (value) {
                                if (_selectedType == ProductType.consumable) {
                                  return null;
                                }
                                final text = (value ?? '').trim();
                                if (text.isEmpty) {
                                  return null;
                                }
                                final parsed = Money.tryParse(text);
                                if (parsed == null || !parsed.isPositive) {
                                  return AppErrorMessages.invalidSellingPrice;
                                }
                                return null;
                              },
                            ),
                          ],
                          if (!isVariantSelected) ...[
                            const SizedBox(height: AppSpacing.lg),
                            LabeledInputField(
                              key: const ValueKey<String>(
                                'low-stock-threshold-field',
                              ),
                              label: 'حد التنبيه لانخفاض المخزون (اختياري)',
                              hintText: 'مثال: 5',
                              unitLabel: selectedUnit?.name,
                              controller: _thresholdController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              textInputAction: TextInputAction.done,
                              validator: (value) {
                                final text = (value ?? '').trim();
                                if (text.isEmpty) {
                                  return null;
                                }
                                final parsed = ScaledQuantity.tryParseDecimal(
                                  text,
                                );
                                if (parsed == null || parsed.isNegative) {
                                  return AppErrorMessages
                                      .quantityMustBeNonNegative;
                                }
                                return null;
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    PrimaryButton(
                      label: widget.isEditing ? 'حفظ التعديلات' : 'حفظ المنتج',
                      icon: LucideIcons.check,
                      isFullWidth: true,
                      isLoading: _isSaving,
                      onPressed: dropdownUnits.isEmpty ? null : _submit,
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label, this.isRequired = false});

  final String label;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(child: Text(label, style: AppTypography.titleSmall)),
        if (isRequired) ...[
          const SizedBox(width: AppSpacing.xs),
          Text(
            '*',
            style: AppTypography.titleSmall.copyWith(
              color: AppColors.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}

class _ProductTypeOption extends StatelessWidget {
  const _ProductTypeOption({
    required this.type,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final ProductType type;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primarySurface : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.md,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  icon,
                  size: 18,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    type.labelAr,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: AppTypography.labelMedium.copyWith(
                      color: selected
                          ? AppColors.primary
                          : AppColors.textPrimary,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
