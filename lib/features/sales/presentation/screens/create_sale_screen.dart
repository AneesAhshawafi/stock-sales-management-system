import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/sale_line_input.dart';
import '../providers/sales_providers.dart';
import '../widgets/sales_back_button.dart';

/// Multi-line invoice builder (`/sales/new` & `/sales/new?editId=...`):
/// binds to the configured sales warehouse (`sales_warehouse_id`), displays live
/// available stock per selected product, defaults invoice date from
/// `centralWorkingDateProvider`, supports multiple document attachments, and
/// enables atomic in-place editing of posted invoices.
class CreateSaleScreen extends ConsumerStatefulWidget {
  const CreateSaleScreen({this.editSaleId, super.key});

  final int? editSaleId;

  @override
  ConsumerState<CreateSaleScreen> createState() => _CreateSaleScreenState();
}

class _CreateSaleScreenState extends ConsumerState<CreateSaleScreen> {
  final ScrollController _scrollController = ScrollController();
  final List<_SaleLineDraft> _lines = <_SaleLineDraft>[];

  late DateTime _occurredAt;
  int? _editWarehouseId;
  String? _editWarehouseName;
  final Map<int, ScaledQuantity> _originalQuantitiesByProduct =
      <int, ScaledQuantity>{};

  List<DocumentAttachment> _existingAttachments = const <DocumentAttachment>[];
  final Set<int> _removedAttachmentIds = <int>{};
  List<PendingDocumentDraft> _documentDrafts = const <PendingDocumentDraft>[];

  bool _isLoadingExisting = false;
  bool _isSubmitting = false;
  String? _formError;

  bool get _isEditMode => widget.editSaleId != null;

  @override
  void initState() {
    super.initState();
    _occurredAt = ref
        .read(centralWorkingDateProvider.notifier)
        .effectiveDateTime();
    if (_isEditMode) {
      _isLoadingExisting = true;
      Future<void>.microtask(_loadExistingSale);
    } else {
      _lines.add(_SaleLineDraft());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _loadExistingSale() async {
    try {
      final getDetails = await ref.read(getSaleDetailsUseCaseProvider.future);
      final details = await getDetails(widget.editSaleId!);
      final products = await ref.read(saleableActiveProductsProvider.future);
      if (!mounted) return;

      if (!details.sale.canBeEdited) {
        setState(() {
          _isLoadingExisting = false;
          _formError = 'لا يمكن تعديل فاتورة معكوسة أو غير معتمدة.';
        });
        return;
      }

      final productsById = <int, Product>{for (final p in products) p.id: p};
      final origQty = <int, ScaledQuantity>{};

      for (final line in _lines) {
        line.dispose();
      }
      _lines.clear();

      for (final line in details.lines) {
        final matchedProduct =
            productsById[line.productId] ??
            Product(
              id: line.productId,
              name: line.productName ?? 'منتج #${line.productId}',
              productType: ProductType.saleable,
              unitId: 1,
              unitName: line.unitName,
              sellingPrice: line.unitPrice,
              lowStockThreshold: ScaledQuantity.zero,
              isActive: true,
              createdAt: details.sale.createdAt,
              updatedAt: details.sale.createdAt,
            );

        final stockKey = matchedProduct.stockProductId;
        origQty[stockKey] =
            (origQty[stockKey] ?? ScaledQuantity.zero) + line.quantity;

        final draft = _SaleLineDraft(
          initialQty: line.quantity.toDisplayString(),
          initialPrice: line.unitPrice.minorAmount.toString(),
        )..selectedProduct = matchedProduct;
        _lines.add(draft);
      }
      if (_lines.isEmpty) {
        _lines.add(_SaleLineDraft());
      }

      setState(() {
        _occurredAt = details.sale.occurredAt;
        _editWarehouseId = details.sale.warehouseId;
        _editWarehouseName = details.warehouseName;
        _originalQuantitiesByProduct
          ..clear()
          ..addAll(origQty);
        _existingAttachments = details.effectiveAttachments;
        _isLoadingExisting = false;
        _formError = null;
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isLoadingExisting = false;
        _formError = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingExisting = false;
        _formError = AppErrorMessages.unexpected;
      });
    }
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(0);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _occurredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurredAt.hour,
        _occurredAt.minute,
        _occurredAt.second,
      );
      _formError = null;
    });
  }

  void _resetToToday() {
    final now = ref.read(clockProvider).now();
    setState(() {
      _occurredAt = DateTime(
        now.year,
        now.month,
        now.day,
        _occurredAt.hour,
        _occurredAt.minute,
        _occurredAt.second,
      );
      _formError = null;
    });
  }

  void _addLine() {
    setState(() {
      _lines.add(_SaleLineDraft());
      _formError = null;
    });
  }

  void _removeLine(int index) {
    setState(() {
      final removed = _lines.removeAt(index);
      removed.dispose();
      _formError = null;
    });
  }

  void _onProductSelected(int index, Product? product) {
    setState(() {
      final line = _lines[index];
      line.selectedProduct = product;
      line.productError = null;
      _formError = null;
      if (product != null && product.sellingPrice != null) {
        line.priceController.text = product.sellingPrice!.minorAmount
            .toString();
        line.priceError = null;
      } else if (product != null && product.sellingPrice == null) {
        line.priceController.clear();
      }
    });
  }

  Money get _invoiceTotal {
    var total = Money.zero;
    for (final line in _lines) {
      final lineTotal = line.computeLineTotal();
      if (lineTotal != null) {
        total = total + lineTotal;
      }
    }
    return total;
  }

  List<SaleLineInput>? _validateAndBuildInputs() {
    if (_lines.isEmpty) {
      setState(() {
        _formError = AppErrorMessages.emptyInvoice;
      });
      _scrollToTop();
      return null;
    }

    var isValid = true;
    final inputs = <SaleLineInput>[];

    setState(() {
      _formError = null;
      for (final line in _lines) {
        line.productError = null;
        line.qtyError = null;
        line.priceError = null;

        final product = line.selectedProduct;
        if (product == null) {
          line.productError = 'اختر المنتج.';
          isValid = false;
        } else if (product.productType != ProductType.saleable) {
          line.productError = AppErrorMessages.consumableNotSaleable;
          isValid = false;
        }

        final qty = ScaledQuantity.tryParseDecimal(line.qtyController.text);
        if (qty == null || !qty.isPositive) {
          line.qtyError = AppErrorMessages.quantityMustBePositive;
          isValid = false;
        }

        final price = Money.tryParse(line.priceController.text);
        if (price == null || !price.isPositive) {
          line.priceError = AppErrorMessages.invalidSellingPrice;
          isValid = false;
        }

        if (product != null &&
            product.productType == ProductType.saleable &&
            qty != null &&
            qty.isPositive &&
            price != null &&
            price.isPositive) {
          final lineTotal = price.multiplyByScaledQuantity(qty);
          if (!lineTotal.isPositive) {
            line.priceError = AppErrorMessages.invalidSellingPrice;
            isValid = false;
          } else {
            inputs.add(
              SaleLineInput(
                productId: product.id,
                quantity: qty,
                unitPrice: price,
              ),
            );
          }
        }
      }
    });

    if (!isValid) {
      _scrollToTop();
      return null;
    }
    return inputs;
  }

  Future<void> _submit({
    required int warehouseId,
    bool adoptZeroOpeningIfMissing = false,
  }) async {
    final inputs = _validateAndBuildInputs();
    if (inputs == null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      if (_isEditMode) {
        final updateSale = await ref.read(updateSaleUseCaseProvider.future);
        await updateSale(
          saleId: widget.editSaleId!,
          lines: inputs,
          occurredAt: _occurredAt,
          warehouseId: warehouseId,
          addedDocuments: _documentDrafts,
          removedDocumentIds: _removedAttachmentIds.toList(growable: false),
        );
        if (!mounted) return;
        invalidateSalesProviders(ref, saleId: widget.editSaleId);
        AppSnackBarFeedback.showSuccess(
          context,
          'تم حفظ تعديلات الفاتورة بنجاح.',
        );
        popSalesScreen(context, true);
      } else {
        final createAndPostSale = await ref.read(
          createAndPostSaleUseCaseProvider.future,
        );
        await createAndPostSale(
          lines: inputs,
          occurredAt: _occurredAt,
          warehouseId: warehouseId,
          documentDrafts: _documentDrafts,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        );
        if (!mounted) return;
        invalidateSalesProviders(ref);
        AppSnackBarFeedback.showSuccess(context, 'تم اعتماد الفاتورة بنجاح.');
        popSalesScreen(context, true);
      }
    } on ZeroOpeningConfirmationRequiredFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      if (!_isEditMode &&
          failure.target == OpeningBalanceTarget.cashbox &&
          !adoptZeroOpeningIfMissing) {
        final confirmed = await ConfirmActionDialog.show(
          context,
          title: 'اعتماد الرصيد الافتتاحي للخزنة',
          message: failure.message,
          confirmLabel: 'متابعة',
          cancelLabel: 'إلغاء',
          icon: LucideIcons.wallet,
        );
        if (confirmed && mounted) {
          await _submit(
            warehouseId: warehouseId,
            adoptZeroOpeningIfMissing: true,
          );
        }
        return;
      }
      setState(() {
        _formError = failure.message;
      });
      _scrollToTop();
      AppSnackBarFeedback.showError(context, failure);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _formError = failure.message;
      });
      _scrollToTop();
      AppSnackBarFeedback.showError(context, failure);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _formError = AppErrorMessages.transactionAborted;
      });
      _scrollToTop();
      AppSnackBarFeedback.showError(
        context,
        AppErrorMessages.transactionAborted,
      );
    }
  }

  Map<int, ScaledQuantity> _computeRequestedTotalsByProduct() {
    final map = <int, ScaledQuantity>{};
    for (final line in _lines) {
      final product = line.selectedProduct;
      if (product == null) continue;
      final qty = ScaledQuantity.tryParseDecimal(line.qtyController.text);
      if (qty == null || !qty.isPositive) continue;
      final stockKey = product.stockProductId;
      map[stockKey] = (map[stockKey] ?? ScaledQuantity.zero) + qty;
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(saleableActiveProductsProvider);
    final linkedWarehouseAsync = ref.watch(salesLinkedWarehouseProvider);

    final activeWarehouseId =
        _editWarehouseId ?? linkedWarehouseAsync.value?.id ?? 1;
    final activeWarehouseName =
        _editWarehouseName ??
        linkedWarehouseAsync.value?.name ??
        'المخزن الرئيسي';

    final summariesAsync = ref.watch(
      salesWarehouseStockSummariesByIdProvider(activeWarehouseId),
    );
    final summaryByProductId = summariesAsync.hasValue
        ? <int, ProductStockSummary>{
            for (final s in summariesAsync.value!) s.productId: s,
          }
        : null;
    final requestedByProduct = _computeRequestedTotalsByProduct();

    return AsyncOperationOverlay(
      isBusy: _isSubmitting,
      busyLabel: _isEditMode
          ? 'جاري حفظ تعديلات الفاتورة...'
          : 'جاري اعتماد الفاتورة...',
      child: Scaffold(
        appBar: AppBar(
          leading: const SalesBackButton(),
          title: Text(_isEditMode ? 'تعديل فاتورة بيع' : 'بيع جديد'),
        ),
        body: _isLoadingExisting
            ? const Center(child: CircularProgressIndicator())
            : productsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => EmptyStateView(
                  icon: LucideIcons.alertTriangle,
                  title: 'تعذر تحميل المنتجات',
                  description: error is AppFailure ? error.message : '$error',
                  actionLabel: 'إعادة المحاولة',
                  onAction: () =>
                      ref.invalidate(saleableActiveProductsProvider),
                ),
                data: (rawProducts) {
                  final saleableProducts = rawProducts
                      .where(
                        (p) =>
                            p.productType == ProductType.saleable && p.isActive,
                      )
                      .toList(growable: false);

                  // Ensure any historical product in edit mode stays selectable.
                  final knownIds = saleableProducts.map((p) => p.id).toSet();
                  final combinedProducts = <Product>[...saleableProducts];
                  for (final line in _lines) {
                    final selected = line.selectedProduct;
                    if (selected != null && !knownIds.contains(selected.id)) {
                      combinedProducts.add(selected);
                      knownIds.add(selected.id);
                    }
                  }

                  if (combinedProducts.isEmpty) {
                    return const EmptyStateView(
                      icon: LucideIcons.package,
                      title: 'لا توجد بضائع قابلة للبيع',
                      description: 'أضف منتجات مصنفة كبضاعة قابلة للبيع أولاً من شاشة المنتجات.',
                    );
                  }

                  return SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_formError != null) ...[
                          _ErrorBanner(message: _formError!),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        AppCard(
                          key: const Key('sale_form_context_card'),
                          backgroundColor: AppColors.primarySurface,
                          borderColor: AppColors.primary.withValues(
                            alpha: 0.25,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                LucideIcons.warehouse,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  'مخزن البيع: $activeWarehouseName',
                                  style: AppTypography.titleSmall.copyWith(
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              InkWell(
                                key: const Key('sale_date_picker_button'),
                                onTap: _isSubmitting ? null : _pickDate,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.controlRadius,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                    vertical: AppSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.card,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.controlRadius,
                                    ),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.calendar,
                                        size: 14,
                                        color: AppColors.primary,
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                      Text(
                                        IsoDate.formatDate(_occurredAt),
                                        style:
                                            AppTypography.asTabular(
                                              AppTypography.labelMedium,
                                            ).copyWith(
                                              color: AppColors.textPrimary,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        OperationDateReminderBanner(
                          selectedDate: _occurredAt,
                          onPickDate: _pickDate,
                          onResetToToday: _resetToToday,
                        ),
                        for (var i = 0; i < _lines.length; i++) ...[
                          Builder(
                            builder: (context) {
                              final selected = _lines[i].selectedProduct;
                              ScaledQuantity? effectiveAvailable;
                              ScaledQuantity? totalRequestedForProduct;
                              if (selected != null &&
                                  summaryByProductId != null) {
                                final stockKey = selected.stockProductId;
                                final baseBalance =
                                    summaryByProductId[stockKey]
                                        ?.currentBalance ??
                                    ScaledQuantity.zero;
                                final originalForEdit = _isEditMode
                                    ? (_originalQuantitiesByProduct[stockKey] ??
                                          ScaledQuantity.zero)
                                    : ScaledQuantity.zero;
                                effectiveAvailable =
                                    baseBalance + originalForEdit;
                                totalRequestedForProduct =
                                    requestedByProduct[stockKey];
                              }

                              return _SaleLineCard(
                                index: i,
                                draft: _lines[i],
                                products: combinedProducts,
                                warehouseName: activeWarehouseName,
                                availableStock: effectiveAvailable,
                                totalRequestedForProduct:
                                    totalRequestedForProduct,
                                canRemove: _lines.length > 1,
                                enabled: !_isSubmitting,
                                onProductChanged: (product) =>
                                    _onProductSelected(i, product),
                                onChanged: () => setState(() {
                                  _formError = null;
                                }),
                                onRemove: () => _removeLine(i),
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        SecondaryButton(
                          label: 'إضافة صنف',
                          icon: LucideIcons.plus,
                          isFullWidth: true,
                          onPressed: _isSubmitting ? null : _addLine,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppCard(
                          backgroundColor: AppColors.primarySurface,
                          borderColor: AppColors.primary.withValues(
                            alpha: 0.25,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'إجمالي الفاتورة',
                                style: AppTypography.titleMedium.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                _invoiceTotal.format(),
                                style: AppTypography.headlineSmall.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        MultiDocumentAttachmentField(
                          documentType: DocumentType.saleDocument,
                          label: 'صور ومستندات الفاتورة (اختياري)',
                          drafts: _documentDrafts,
                          existingAttachments: _existingAttachments,
                          removedAttachmentIds: _removedAttachmentIds,
                          enabled: !_isSubmitting,
                          onDraftsChanged: (drafts) {
                            setState(() {
                              _documentDrafts = drafts;
                            });
                          },
                          onToggleRemoveExisting: _isEditMode
                              ? (docId) {
                                  setState(() {
                                    if (_removedAttachmentIds.contains(docId)) {
                                      _removedAttachmentIds.remove(docId);
                                    } else {
                                      _removedAttachmentIds.add(docId);
                                    }
                                  });
                                }
                              : null,
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        PrimaryButton(
                          label: _isEditMode
                              ? 'حفظ التعديلات'
                              : 'اعتماد الفاتورة',
                          icon: LucideIcons.check,
                          isFullWidth: true,
                          isLoading: _isSubmitting,
                          onPressed: _isSubmitting
                              ? null
                              : () => _submit(warehouseId: activeWarehouseId),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _SaleLineDraft {
  _SaleLineDraft({String initialQty = '1', String initialPrice = ''})
    : qtyController = TextEditingController(text: initialQty),
      priceController = TextEditingController(text: initialPrice);

  Product? selectedProduct;
  final TextEditingController qtyController;
  final TextEditingController priceController;

  String? productError;
  String? qtyError;
  String? priceError;

  Money? computeLineTotal() {
    final qty = ScaledQuantity.tryParseDecimal(qtyController.text);
    final price = Money.tryParse(priceController.text);
    if (qty == null || !qty.isPositive || price == null || !price.isPositive) {
      return null;
    }
    return price.multiplyByScaledQuantity(qty);
  }

  void dispose() {
    qtyController.dispose();
    priceController.dispose();
  }
}

class _SaleLineCard extends StatelessWidget {
  const _SaleLineCard({
    required this.index,
    required this.draft,
    required this.products,
    required this.warehouseName,
    required this.availableStock,
    required this.totalRequestedForProduct,
    required this.canRemove,
    required this.enabled,
    required this.onProductChanged,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final _SaleLineDraft draft;
  final List<Product> products;
  final String warehouseName;
  final ScaledQuantity? availableStock;
  final ScaledQuantity? totalRequestedForProduct;
  final bool canRemove;
  final bool enabled;
  final ValueChanged<Product?> onProductChanged;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final lineTotal = draft.computeLineTotal();
    final unitName = draft.selectedProduct?.unitName;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'البند ${index + 1}',
                style: AppTypography.titleMedium.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              if (canRemove)
                IconButton(
                  tooltip: 'حذف البند',
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: AppColors.danger,
                  ),
                  onPressed: enabled ? onRemove : null,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'المنتج *',
            style: AppTypography.labelLarge.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<int>(
            initialValue: draft.selectedProduct?.id,
            isExpanded: true,
            decoration: InputDecoration(
              hintText: 'اختر المنتج',
              errorText: draft.productError,
            ),
            items: products
                .map((product) {
                  final priceHint = product.sellingPrice != null
                      ? ' • ${product.sellingPrice!.format()}'
                      : '';
                  final unitHint = product.unitName != null
                      ? ' (${product.unitName})'
                      : '';
                  return DropdownMenuItem<int>(
                    value: product.id,
                    child: Text(
                      '${product.name}$unitHint$priceHint',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                })
                .toList(growable: false),
            onChanged: enabled
                ? (productId) {
                    if (productId == null) {
                      onProductChanged(null);
                      return;
                    }
                    final found = products.firstWhere((p) => p.id == productId);
                    onProductChanged(found);
                  }
                : null,
          ),
          if (draft.selectedProduct != null && availableStock != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _LineStockAvailabilityBanner(
              lineIndex: index,
              warehouseName: warehouseName,
              unitName: unitName ?? '',
              parentProductName: draft.selectedProduct!.isVariant
                  ? (draft.selectedProduct!.parentProductName ?? 'المنتج الأب')
                  : null,
              availableStock: availableStock!,
              totalRequested: totalRequestedForProduct ?? ScaledQuantity.zero,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LabeledInputField(
                  label: 'الكمية',
                  isRequired: true,
                  controller: draft.qtyController,
                  unitLabel: unitName,
                  errorText: draft.qtyError,
                  enabled: enabled,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩.٫]')),
                  ],
                  onChanged: (_) {
                    draft.qtyError = null;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: LabeledInputField(
                  label: 'سعر الوحدة',
                  isRequired: true,
                  controller: draft.priceController,
                  unitLabel: Money.currencySymbolAr,
                  errorText: draft.priceError,
                  enabled: enabled,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩,]')),
                  ],
                  onChanged: (_) {
                    draft.priceError = null;
                    onChanged();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'إجمالي البند',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                (lineTotal ?? Money.zero).format(),
                style: AppTypography.titleMedium.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LineStockAvailabilityBanner extends StatelessWidget {
  const _LineStockAvailabilityBanner({
    required this.lineIndex,
    required this.warehouseName,
    required this.unitName,
    required this.availableStock,
    required this.totalRequested,
    this.parentProductName,
  });

  final int lineIndex;
  final String warehouseName;
  final String unitName;
  final ScaledQuantity availableStock;
  final ScaledQuantity totalRequested;
  final String? parentProductName;

  @override
  Widget build(BuildContext context) {
    final remaining = availableStock - totalRequested;
    final isExceeded =
        remaining.isNegative || availableStock <= ScaledQuantity.zero;
    final unitSuffix = unitName.isEmpty ? '' : ' $unitName';
    final bgColor = isExceeded
        ? AppColors.errorSurface
        : AppColors.neutralSurface;
    final borderColor = isExceeded ? AppColors.danger : AppColors.border;
    final textColor = isExceeded ? AppColors.danger : AppColors.textPrimary;

    return Container(
      key: Key('sale_line_stock_info_$lineIndex'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(
            isExceeded ? LucideIcons.alertCircle : LucideIcons.boxes,
            size: 15,
            color: textColor,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'المتوفر${parentProductName != null ? ' من $parentProductName' : ''} في $warehouseName: ${availableStock.toDisplayString()}$unitSuffix'
              '${totalRequested.isPositive ? ' • المتبقي بعد البيع: ${remaining.toDisplayString()}$unitSuffix' : ''}',
              style: AppTypography.asTabular(AppTypography.bodySmall)
                  .copyWith(color: textColor, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.errorSurface,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.alertTriangle,
            size: 18,
            color: AppColors.danger,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodyMedium.copyWith(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}
