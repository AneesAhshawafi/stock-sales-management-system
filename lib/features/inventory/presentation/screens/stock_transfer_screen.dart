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

/// Multi-product screen for posting or editing an inter-warehouse transfer
/// («تحويل مخزني»).
class StockTransferScreen extends ConsumerStatefulWidget {
  const StockTransferScreen({super.key, this.editMovementId});

  final int? editMovementId;

  @override
  ConsumerState<StockTransferScreen> createState() =>
      _StockTransferScreenState();
}

class _StockTransferScreenState extends ConsumerState<StockTransferScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _documentNumberController =
      TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  final List<EditableStockLine> _lines = <EditableStockLine>[];
  int _sourceWarehouseId = 1;
  int? _targetWarehouseId;
  late DateTime _occurredAt;

  List<PendingDocumentDraft> _addedDrafts = const <PendingDocumentDraft>[];
  List<DocumentAttachment> _existingAttachments = const <DocumentAttachment>[];
  final Set<int> _removedAttachmentIds = <int>{};

  bool _isLoadingExisting = false;
  bool _isSaving = false;
  String? _formError;

  bool get _isEditMode => widget.editMovementId != null;

  @override
  void initState() {
    super.initState();
    _sourceWarehouseId = ref.read(selectedInventoryWarehouseIdProvider);
    _occurredAt = StockMovementFormHelper.initialOperationDate(ref);
    if (_isEditMode) {
      _isLoadingExisting = true;
      Future<void>.microtask(_loadExistingMovement);
    } else {
      _lines.add(EditableStockLine());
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
        _sourceWarehouseId = entry.warehouseId;
        _targetWarehouseId = entry.targetWarehouseId;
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
          _lines.add(EditableStockLine());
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

  Future<void> _submit() async {
    if (_isSaving || _isLoadingExisting) return;

    final validation = StockMovementFormHelper.validateAndExtractLines(_lines);
    final isFormValid = _formKey.currentState?.validate() ?? false;
    setState(() {
      _formError = validation.error;
    });
    if (!isFormValid || validation.lines == null) {
      return;
    }

    final targetId = _targetWarehouseId;
    if (targetId == null || targetId == _sourceWarehouseId) {
      setState(() {
        _formError = 'يجب اختيار مخزن مصدر ومخزن وجهة مختلفين.';
      });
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
          warehouseId: _sourceWarehouseId,
          targetWarehouseId: targetId,
          lines: validation.lines!,
          occurredAt: _occurredAt,
          description: _descriptionController.text,
          documentNumber: _documentNumberController.text,
          addedDocuments: _addedDrafts,
          removedDocumentIds: _removedAttachmentIds.toList(growable: false),
        );
      } else {
        final useCase = await ref.read(
          postWarehouseTransferUseCaseProvider.future,
        );
        await useCase(
          sourceWarehouseId: _sourceWarehouseId,
          targetWarehouseId: targetId,
          lines: validation.lines!,
          occurredAt: _occurredAt,
          description: _descriptionController.text,
          documentNumber: _documentNumberController.text,
          documentDrafts: _addedDrafts,
        );
      }

      if (!mounted) return;
      setState(() => _isSaving = false);
      invalidateInventoryProviders(ref);
      AppSnackBarFeedback.showSuccess(
        context,
        _isEditMode
            ? 'تم تعديل التحويل المخزني بنجاح.'
            : 'تم اعتماد التحويل المخزني بنجاح.',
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
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _formError = AppErrorMessages.transactionAborted;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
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

    if (_targetWarehouseId == null && warehouses.length > 1) {
      for (final w in warehouses) {
        if (w.id != _sourceWarehouseId) {
          _targetWarehouseId = w.id;
          break;
        }
      }
    }

    final productsAsync = ref.watch(
      warehouseStockProductsProvider(_sourceWarehouseId),
    );

    return AsyncOperationOverlay(
      isBusy: _isSaving || _isLoadingExisting,
      busyLabel: _isLoadingExisting
          ? 'جاري تحميل بيانات الحركة...'
          : 'جاري حفظ التحويل المخزني...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isEditMode ? 'تعديل تحويل مخزني' : 'تحويل مخزني بين المخازن',
          ),
          leading: const InventoryBackButton(),
        ),
        body: warehouses.length < 2
            ? const Padding(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.warehouse,
                  title: 'أضف مخزناً ثانياً أولاً',
                  description: 'يلزم وجود مخزنين نشطين على الأقل لإجراء عملية تحويل مخزني بينهما.',
                ),
              )
            : productsAsync.when(
                loading: () => const Padding(
                  padding: AppSpacing.pagePadding,
                  child: EmptyStateView(
                    icon: LucideIcons.arrowLeftRight,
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
                    onAction: () => ref.invalidate(
                      warehouseStockProductsProvider(_sourceWarehouseId),
                    ),
                  ),
                ),
                data: (products) {
                  if (products.isEmpty) {
                    return const Padding(
                      padding: AppSpacing.pagePadding,
                      child: EmptyStateView(
                        icon: LucideIcons.package,
                        title: 'لا توجد منتجات نشطة',
                        description: 'أضف منتجاً نشطاً أولاً قبل تسجيل عملية تحويل مخزني.',
                      ),
                    );
                  }

                  final targetOptions = warehouses
                      .where((w) => w.id != _sourceWarehouseId)
                      .toList(growable: false);
                  if (targetOptions.isNotEmpty &&
                      !targetOptions.any((w) => w.id == _targetWarehouseId)) {
                    _targetWarehouseId = targetOptions.first.id;
                  }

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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              WarehousePickerField(
                                label: 'من مخزن (المصدر)',
                                warehouses: warehouses,
                                selectedWarehouseId: _sourceWarehouseId,
                                onChanged: (nextId) {
                                  if (nextId == null) return;
                                  setState(() {
                                    _sourceWarehouseId = nextId;
                                    if (_targetWarehouseId == nextId) {
                                      _targetWarehouseId = warehouses
                                          .firstWhere((w) => w.id != nextId)
                                          .id;
                                    }
                                    _formError = null;
                                  });
                                },
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              WarehousePickerField(
                                label: 'إلى مخزن (الوجهة)',
                                warehouses: targetOptions,
                                selectedWarehouseId: _targetWarehouseId,
                                onChanged: (nextId) {
                                  setState(() {
                                    _targetWarehouseId = nextId;
                                    _formError = null;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        StockMovementLinesEditor(
                          lines: _lines,
                          products: products,
                          quantityLabel: 'الكمية المحولة',
                          onAddLine: () {
                            setState(() {
                              _lines.add(EditableStockLine());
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
                                onChanged: (next) =>
                                    setState(() => _occurredAt = next),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              LabeledInputField(
                                key: const Key(
                                  'transfer_document_number_field',
                                ),
                                label: 'رقم مستند التحويل (اختياري)',
                                hintText: 'مثال: TR-2026-01',
                                controller: _documentNumberController,
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              LabeledInputField(
                                key: const Key('transfer_description_field'),
                                label: 'ملاحظة / وصف (اختياري)',
                                hintText: 'مثال: نقل بضاعة إلى مخزن الفرع',
                                controller: _descriptionController,
                                maxLines: 2,
                                textInputAction: TextInputAction.done,
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              MultiDocumentAttachmentField(
                                documentType: DocumentType.issuePermit,
                                enabled: !_isSaving,
                                drafts: _addedDrafts,
                                existingAttachments: _existingAttachments,
                                removedAttachmentIds: _removedAttachmentIds,
                                onDraftsChanged: (next) =>
                                    setState(() => _addedDrafts = next),
                                onToggleRemoveExisting: (docId) {
                                  setState(() {
                                    if (!_removedAttachmentIds.remove(docId)) {
                                      _removedAttachmentIds.add(docId);
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        PrimaryButton(
                          label: _isEditMode
                              ? 'حفظ التعديلات'
                              : 'اعتماد التحويل المخزني',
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
