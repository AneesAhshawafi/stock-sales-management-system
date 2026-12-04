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

/// Form screen for posting a stock receipt (`quantity > 0`), supporting
/// `require_receipt_document`, zero-opening confirmation (`ConfirmActionDialog`),
/// and offline `DocumentType.receiptSlip` attachment.
class StockReceiptScreen extends ConsumerStatefulWidget {
  const StockReceiptScreen({super.key, this.initialProductId});

  final int? initialProductId;

  @override
  ConsumerState<StockReceiptScreen> createState() => _StockReceiptScreenState();
}

class _StockReceiptScreenState extends ConsumerState<StockReceiptScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _quantityController = TextEditingController();
  final TextEditingController _documentNumberController =
      TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  int? _selectedProductId;
  late DateTime _occurredAt;
  PendingDocumentDraft? _documentDraft;
  String? _documentError;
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

  Future<void> _submit({
    required bool isDocumentRequired,
    bool adoptZeroOpeningIfMissing = false,
  }) async {
    if (_isSaving) return;
    setState(() {
      _formError = null;
      _documentError = null;
    });

    final formValid = _formKey.currentState?.validate() ?? false;
    if (isDocumentRequired && _documentDraft == null) {
      setState(() {
        _documentError = 'إرفاق صورة مستند التوريد مطلوب حسب إعدادات التطبيق.';
      });
      return;
    }
    if (!formValid) {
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
      final useCase = await ref.read(postReceiptUseCaseProvider.future);
      await useCase(
        productId: productId,
        quantity: parsedQuantity,
        occurredAt: _occurredAt,
        description: _descriptionController.text,
        documentNumber: _documentNumberController.text,
        documentDraft: _documentDraft,
        adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      );
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      invalidateInventoryProviders(ref);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم اعتماد التوريد بنجاح.')));
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } on ZeroOpeningConfirmationRequiredFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      final confirmed = await ConfirmActionDialog.show(
        context,
        title: 'اعتماد رصيد افتتاحي صفر',
        message: failure.message,
        confirmLabel: 'متابعة واعتماد',
        cancelLabel: 'إلغاء',
        icon: LucideIcons.alertTriangle,
      );
      if (!confirmed || !mounted) return;
      await _submit(
        isDocumentRequired: isDocumentRequired,
        adoptZeroOpeningIfMissing: true,
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        if (failure.code == 'receipt_document_required') {
          _documentError = failure.message;
        } else {
          _formError = failure.message;
          if (_scrollController.hasClients) {
            _scrollController.jumpTo(0);
          }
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
    final docRequiredAsync = ref.watch(isReceiptDocumentRequiredProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('توريد مخزون'),
        leading: const InventoryBackButton(),
      ),
      body: productsAsync.when(
        loading: () => const Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.packagePlus,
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
                description: 'أضف منتجاً نشطاً أولاً قبل تسجيل عملية توريد.',
              ),
            );
          }

          final isDocumentRequired = docRequiredAsync.value ?? false;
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
                        showOpeningStatus: true,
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
                      const SizedBox(height: AppSpacing.lg),
                      LabeledInputField(
                        key: const Key('receipt_quantity_field'),
                        label: 'الكمية الموردة',
                        hintText: 'مثال: 5 أو 2.5',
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
                        key: const Key('receipt_document_number_field'),
                        label: 'رقم المستند المرجعي (اختياري)',
                        hintText: 'مثال: REC-102',
                        controller: _documentNumberController,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      LabeledInputField(
                        key: const Key('receipt_description_field'),
                        label: 'الوصف (اختياري)',
                        hintText: 'مثال: دفعة توريد جديدة',
                        controller: _descriptionController,
                        maxLines: 2,
                        textInputAction: TextInputAction.done,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      DocumentAttachmentField(
                        documentType: DocumentType.receiptSlip,
                        isRequired: isDocumentRequired,
                        label: isDocumentRequired
                            ? 'صورة مستند التوريد (مطلوبة)'
                            : 'صورة مستند التوريد (اختياري)',
                        draft: _documentDraft,
                        errorText: _documentError,
                        onChanged: (next) {
                          setState(() {
                            _documentDraft = next;
                            _documentError = null;
                          });
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'حفظ التوريد',
                  icon: LucideIcons.check,
                  isFullWidth: true,
                  isLoading: _isSaving,
                  onPressed: () =>
                      _submit(isDocumentRequired: isDocumentRequired),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
