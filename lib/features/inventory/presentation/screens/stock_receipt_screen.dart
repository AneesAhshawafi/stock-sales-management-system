import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';

import '../../domain/entities/warehouse.dart';
import '../providers/inventory_providers.dart';
import '../widgets/inventory_back_button.dart';
import '../widgets/stock_date_picker_field.dart';
import '../widgets/stock_movement_form_helper.dart';
import '../widgets/stock_movement_lines_editor.dart';
import '../widgets/warehouse_picker_field.dart';

/// Multi-product stock receipt screen (`/stock/receipt`) supporting multi-warehouse
/// selection, multi-image attachments, zero-opening confirmation (`ADR-003`),
/// and direct edit mode (`editMovementId`).
class StockReceiptScreen extends ConsumerStatefulWidget {
  const StockReceiptScreen({
    super.key,
    this.initialProductId,
    this.editMovementId,
  });

  final int? initialProductId;
  final int? editMovementId;

  @override
  ConsumerState<StockReceiptScreen> createState() => _StockReceiptScreenState();
}

class _StockReceiptScreenState extends ConsumerState<StockReceiptScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _documentNumberController =
      TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  final List<EditableStockLine> _lines = <EditableStockLine>[];
  int _warehouseId = 1;
  late DateTime _occurredAt;

  List<PendingDocumentDraft> _addedDrafts = const <PendingDocumentDraft>[];
  List<DocumentAttachment> _existingAttachments = const <DocumentAttachment>[];
  final Set<int> _removedAttachmentIds = <int>{};

  bool _isLoadingExisting = false;
  bool _isSaving = false;
  String? _formError;
  String? _documentError;

  bool get _isEditMode => widget.editMovementId != null;

  @override
  void initState() {
    super.initState();
    _warehouseId = ref.read(selectedInventoryWarehouseIdProvider);
    _occurredAt = StockMovementFormHelper.initialOperationDate(ref);
    if (_isEditMode) {
      _isLoadingExisting = true;
      Future<void>.microtask(_loadExistingMovement);
    } else {
      _lines.add(EditableStockLine(productId: widget.initialProductId));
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
      setState(() {
        _warehouseId = entry.warehouseId;
        _occurredAt = entry.occurredAt;
        _documentNumberController.text = entry.documentNumber ?? '';
        _descriptionController.text = entry.description ?? '';
        _existingAttachments = entry.effectiveAttachments;
        for (final line in _lines) {
          line.dispose();
        }
        _lines.clear();
        for (final line in entry.lines) {
          _lines.add(
            EditableStockLine(
              productId: line.productId,
              initialQuantityText: line.quantity.toDisplayString(),
            ),
          );
        }
        if (_lines.isEmpty) {
          _lines.add(EditableStockLine(productId: widget.initialProductId));
        }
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
    _documentNumberController.dispose();
    _descriptionController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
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

  Future<void> _submit({
    required bool isDocumentRequired,
    bool adoptZeroOpeningIfMissing = false,
  }) async {
    if (_isSaving || _isLoadingExisting) return;

    final validation = StockMovementFormHelper.validateAndExtractLines(_lines);
    final isFormValid = _formKey.currentState?.validate() ?? false;
    final remainingDocCount =
        _existingAttachments
            .where((a) => !_removedAttachmentIds.contains(a.id))
            .length +
        _addedDrafts.length;
    final needsDoc = isDocumentRequired && remainingDocCount == 0;

    setState(() {
      _formError = validation.error;
      _documentError = needsDoc
          ? 'إرفاق صورة مستند التوريد مطلوب حسب إعدادات التطبيق.'
          : null;
    });

    if (!isFormValid || validation.lines == null || needsDoc) {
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
          lines: validation.lines!,
          occurredAt: _occurredAt,
          description: _descriptionController.text,
          documentNumber: _documentNumberController.text,
          addedDocuments: _addedDrafts,
          removedDocumentIds: _removedAttachmentIds.toList(growable: false),
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        );
      } else {
        final useCase = await ref.read(postReceiptUseCaseProvider.future);
        await useCase(
          lines: validation.lines!,
          occurredAt: _occurredAt,
          warehouseId: _warehouseId,
          description: _descriptionController.text,
          documentNumber: _documentNumberController.text,
          documentDrafts: _addedDrafts,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        );
      }

      if (!mounted) return;
      setState(() => _isSaving = false);
      invalidateInventoryProviders(ref);
      AppSnackBarFeedback.showSuccess(
        context,
        _isEditMode ? 'تم تعديل التوريد بنجاح.' : 'تم اعتماد التوريد بنجاح.',
      );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } on ZeroOpeningConfirmationRequiredFailure catch (failure) {
      if (!mounted) return;
      setState(() => _isSaving = false);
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
    final docRequiredAsync = ref.watch(isReceiptDocumentRequiredProvider);

    return AsyncOperationOverlay(
      isBusy: _isSaving || _isLoadingExisting,
      busyLabel: _isLoadingExisting
          ? 'جاري تحميل بيانات التوريد...'
          : 'جاري حفظ التوريد...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditMode ? 'تعديل توريد مخزون' : 'توريد مخزون'),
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
                  description: 'أضف منتجاً نشطاً أولاً قبل تسجيل عملية توريد.',
                ),
              );
            }

            final isDocumentRequired = docRequiredAsync.value ?? false;

            return Form(
              key: _formKey,
              child: ListView(
                controller: _scrollController,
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
                    child: WarehousePickerField(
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
                  ),
                  const SizedBox(height: AppSpacing.md),
                  StockMovementLinesEditor(
                    lines: _lines,
                    products: products,
                    quantityLabel: 'الكمية الواردة',
                    showBalance: false,
                    showOpeningStatus: true,
                    firstQuantityFieldKey: const Key('receipt_quantity_field'),
                    onAddLine: () {
                      setState(() {
                        _lines.add(
                          EditableStockLine(productId: widget.initialProductId),
                        );
                        _formError = null;
                      });
                    },
                    onRemoveLine: (index) {
                      setState(() {
                        final removed = _lines.removeAt(index);
                        removed.dispose();
                        _formError = null;
                      });
                    },
                    onProductChanged: (index, chosen) {
                      setState(() {
                        _lines[index].productId = chosen.productId;
                        _lines[index].productError = null;
                        _formError = null;
                      });
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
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
                          label: 'رقم المستند / الفاتورة (اختياري)',
                          hintText: 'مثال: IN-2026-014',
                          controller: _documentNumberController,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        LabeledInputField(
                          key: const Key('receipt_description_field'),
                          label: 'ملاحظة / وصف (اختياري)',
                          hintText: 'مثال: توريد من المورد الرئيسي',
                          controller: _descriptionController,
                          maxLines: 2,
                          textInputAction: TextInputAction.done,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        MultiDocumentAttachmentField(
                          label: isDocumentRequired
                              ? 'صور مستند التوريد (مطلوب)'
                              : 'صور مستند التوريد (اختياري)',
                          documentType: DocumentType.receiptSlip,
                          isRequired: isDocumentRequired,
                          enabled: !_isSaving,
                          drafts: _addedDrafts,
                          existingAttachments: _existingAttachments,
                          removedAttachmentIds: _removedAttachmentIds,
                          errorText: _documentError,
                          onDraftsChanged: (next) {
                            setState(() {
                              _addedDrafts = next;
                              _documentError = null;
                            });
                          },
                          onToggleRemoveExisting: (docId) {
                            setState(() {
                              if (!_removedAttachmentIds.remove(docId)) {
                                _removedAttachmentIds.add(docId);
                              }
                              _documentError = null;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    label: _isEditMode ? 'حفظ التعديلات' : 'حفظ التوريد',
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
      ),
    );
  }
}
