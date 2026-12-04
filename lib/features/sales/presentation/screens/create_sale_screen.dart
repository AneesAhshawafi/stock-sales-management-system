import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_attachment_field.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/sale_line_input.dart';
import '../providers/sales_providers.dart';
import '../widgets/sales_back_button.dart';

/// Multi-line invoice builder (`/sales/new`): displays `saleable` active
/// products only, pre-fills editable unit prices, computes live line and
/// invoice totals in `YER`, supports 1 optional document attachment, and
/// handles cashbox zero-opening confirmation cleanly.
class CreateSaleScreen extends ConsumerStatefulWidget {
  const CreateSaleScreen({super.key});

  @override
  ConsumerState<CreateSaleScreen> createState() => _CreateSaleScreenState();
}

class _CreateSaleScreenState extends ConsumerState<CreateSaleScreen> {
  final List<_SaleLineDraft> _lines = <_SaleLineDraft>[_SaleLineDraft()];
  PendingDocumentDraft? _documentDraft;
  bool _isSubmitting = false;
  String? _formError;

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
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
      return null;
    }
    return inputs;
  }

  Future<void> _submit({bool adoptZeroOpeningIfMissing = false}) async {
    final inputs = _validateAndBuildInputs();
    if (inputs == null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      final createAndPostSale = await ref.read(
        createAndPostSaleUseCaseProvider.future,
      );
      await createAndPostSale(
        lines: inputs,
        documentDraft: _documentDraft,
        adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      );

      if (!mounted) return;
      invalidateSalesProviders(ref);
      popSalesScreen(context, true);
    } on ZeroOpeningConfirmationRequiredFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      if (failure.target == OpeningBalanceTarget.cashbox &&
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
          await _submit(adoptZeroOpeningIfMissing: true);
        }
        return;
      }
      setState(() {
        _formError = failure.message;
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _formError = failure.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _formError = AppErrorMessages.transactionAborted;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(saleableActiveProductsProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const SalesBackButton(),
        title: const Text('بيع جديد'),
      ),
      body: productsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView(
          icon: LucideIcons.alertTriangle,
          title: 'تعذر تحميل المنتجات',
          description: error is AppFailure ? error.message : '$error',
          actionLabel: 'إعادة المحاولة',
          onAction: () => ref.invalidate(saleableActiveProductsProvider),
        ),
        data: (rawProducts) {
          final saleableProducts = rawProducts
              .where((p) => p.productType == ProductType.saleable && p.isActive)
              .toList(growable: false);

          if (saleableProducts.isEmpty) {
            return const EmptyStateView(
              icon: LucideIcons.package,
              title: 'لا توجد بضائع قابلة للبيع',
              description:
                  'أضف منتجات مصنفة كبضاعة قابلة للبيع أولاً من شاشة المنتجات.',
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_formError != null) ...[
                  _ErrorBanner(message: _formError!),
                  const SizedBox(height: AppSpacing.md),
                ],
                for (var i = 0; i < _lines.length; i++) ...[
                  _SaleLineCard(
                    index: i,
                    draft: _lines[i],
                    products: saleableProducts,
                    canRemove: _lines.length > 1,
                    enabled: !_isSubmitting,
                    onProductChanged: (product) =>
                        _onProductSelected(i, product),
                    onChanged: () => setState(() {
                      _formError = null;
                    }),
                    onRemove: () => _removeLine(i),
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
                  borderColor: AppColors.primary.withValues(alpha: 0.25),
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
                DocumentAttachmentField(
                  documentType: DocumentType.saleDocument,
                  draft: _documentDraft,
                  enabled: !_isSubmitting,
                  onChanged: (draft) {
                    setState(() {
                      _documentDraft = draft;
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.xl),
                PrimaryButton(
                  label: 'اعتماد الفاتورة',
                  icon: LucideIcons.check,
                  isFullWidth: true,
                  isLoading: _isSubmitting,
                  onPressed: _isSubmitting ? null : () => _submit(),
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SaleLineDraft {
  _SaleLineDraft()
    : qtyController = TextEditingController(text: '1'),
      priceController = TextEditingController();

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
    required this.canRemove,
    required this.enabled,
    required this.onProductChanged,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final _SaleLineDraft draft;
  final List<Product> products;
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
