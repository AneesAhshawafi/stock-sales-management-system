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
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_attachment_field.dart';

import '../../domain/entities/product_stock_summary.dart';
import '../providers/inventory_providers.dart';
import '../widgets/inventory_back_button.dart';
import '../widgets/stock_date_picker_field.dart';
import '../widgets/stock_product_picker_field.dart';

/// Form screen for posting a stock issue (`quantity > 0`), showing available
/// balance and preventing negative stock.
class StockIssueScreen extends ConsumerStatefulWidget {
  const StockIssueScreen({super.key, this.initialProductId});

  final int? initialProductId;

  @override
  ConsumerState<StockIssueScreen> createState() => _StockIssueScreenState();
}

class _StockIssueScreenState extends ConsumerState<StockIssueScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _quantityController = TextEditingController();
  final TextEditingController _documentNumberController =
      TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  int? _selectedProductId;
  late DateTime _occurredAt;
  PendingDocumentDraft? _documentDraft;
  String? _formError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedProductId = widget.initialProductId;
    _occurredAt = ref.read(clockProvider).now();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _quantityController.dispose();
    _documentNumberController.dispose();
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
    if (parsedQuantity == null || !parsedQuantity.isPositive) {
      setState(() {
        _formError = AppErrorMessages.quantityMustBePositive;
      });
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final useCase = await ref.read(postIssueUseCaseProvider.future);
      await useCase(
        productId: productId,
        quantity: parsedQuantity,
        occurredAt: _occurredAt,
        description: _descriptionController.text,
        documentNumber: _documentNumberController.text,
        documentDraft: _documentDraft,
      );
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      invalidateInventoryProviders(ref);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم اعتماد التصريف بنجاح.')));
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _formError = failure.message;
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _formError = AppErrorMessages.transactionAborted;
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(activeStockProductsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('تصريف مخزون'),
        leading: const InventoryBackButton(),
      ),
      body: productsAsync.when(
        loading: () => const Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.packageMinus,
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
                description: 'أضف منتجاً نشطاً أولاً قبل تسجيل عملية تصريف.',
              ),
            );
          }

          final selected = _findSelected(products);

          return Form(
            key: _formKey,
            child: ListView(
              controller: _scrollController,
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
                        showBalance: true,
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
                      if (selected != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppCard(
                          backgroundColor: AppColors.neutralSurface,
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                LucideIcons.boxes,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'الرصيد المتاح: ${selected.currentBalance.toDisplayString()} ${selected.unitName}',
                                  style: AppTypography.numericBody,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      LabeledInputField(
                        key: const Key('issue_quantity_field'),
                        label: 'الكمية المصرفة',
                        hintText: 'مثال: 2 أو 1.5',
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
                          if (parsed == null || !parsed.isPositive) {
                            return AppErrorMessages.quantityMustBePositive;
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
                        key: const Key('issue_document_number_field'),
                        label: 'رقم إذن التصريف (اختياري)',
                        hintText: 'مثال: ISS-015',
                        controller: _documentNumberController,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      LabeledInputField(
                        key: const Key('issue_description_field'),
                        label: 'الوصف (اختياري)',
                        hintText: 'مثال: استخدام تشغيل يومي',
                        controller: _descriptionController,
                        maxLines: 2,
                        textInputAction: TextInputAction.done,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      DocumentAttachmentField(
                        documentType: DocumentType.issuePermit,
                        label: 'صورة إذن التصريف (اختياري)',
                        draft: _documentDraft,
                        onChanged: (next) {
                          setState(() {
                            _documentDraft = next;
                          });
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'حفظ التصريف',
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
