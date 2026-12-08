import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_attachment_field.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';

import '../../domain/entities/stock_ledger_entry.dart';
import '../../domain/entities/stock_movement_type.dart';
import '../providers/inventory_providers.dart';
import '../widgets/inventory_back_button.dart';
import '../widgets/stock_semantic_badges.dart';
import 'stock_movement_details_screen.dart';

/// Audit log screen displaying stock movements with semantic type/direction
/// badges, warehouse routing, user display name, document gallery preview,
/// filters, tap-for-details navigation, and reversal (`عكس الحركة`).
class StockLedgerScreen extends ConsumerStatefulWidget {
  const StockLedgerScreen({
    super.key,
    this.initialProductId,
    this.initialProductName,
    this.initialWarehouseId,
  });

  final int? initialProductId;
  final String? initialProductName;
  final int? initialWarehouseId;

  @override
  ConsumerState<StockLedgerScreen> createState() => _StockLedgerScreenState();
}

class _StockLedgerScreenState extends ConsumerState<StockLedgerScreen> {
  int? _productId;
  String? _productName;
  int? _warehouseId;
  StockMovementType? _selectedType;
  DateTime? _selectedDay;
  final Set<int> _reversingMovementIds = <int>{};

  @override
  void initState() {
    super.initState();
    _productId = widget.initialProductId;
    _productName = widget.initialProductName;
    _warehouseId = widget.initialWarehouseId;
  }

  StockLedgerFilter get _currentFilter => StockLedgerFilter(
    productId: _productId,
    warehouseId: _warehouseId,
    type: _selectedType,
    day: _selectedDay,
  );

  Future<void> _pickDay() async {
    final now = ref.read(clockProvider).now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDay = picked;
    });
  }

  Future<void> _openDetails(StockLedgerEntry entry) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => StockMovementDetailsScreen(movementId: entry.id),
      ),
    );
  }

  Future<void> _reverseEntry(StockLedgerEntry entry) async {
    if (_reversingMovementIds.contains(entry.id)) return;

    final confirmed = await ConfirmActionDialog.show(
      context,
      title: 'عكس الحركة',
      message:
          'سيتم تسجيل حركة تصحيح عكسية للحركة #${entry.id} وإبقاء السجل الأصلي للتدقيق. هل تريد المتابعة؟',
      confirmLabel: 'عكس الحركة',
      cancelLabel: 'إلغاء',
      isDestructive: true,
      icon: LucideIcons.rotateCcw,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _reversingMovementIds.add(entry.id);
    });

    try {
      final useCase = await ref.read(
        reverseStockMovementUseCaseProvider.future,
      );
      await useCase(
        movementId: entry.id,
        occurredAt: ref.read(clockProvider).now(),
      );
      if (!mounted) return;
      invalidateInventoryProviders(ref);
      AppSnackBarFeedback.showSuccess(
        context,
        'تم عكس الحركة وتسجيل حركة التصحيح بنجاح.',
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      AppSnackBarFeedback.showError(context, failure);
    } catch (_) {
      if (!mounted) return;
      AppSnackBarFeedback.showError(
        context,
        AppErrorMessages.transactionAborted,
      );
    } finally {
      if (mounted) {
        setState(() {
          _reversingMovementIds.remove(entry.id);
        });
      }
    }
  }

  void _resetFilters() {
    setState(() {
      _productId = null;
      _productName = null;
      _warehouseId = null;
      _selectedType = null;
      _selectedDay = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ledgerAsync = ref.watch(stockLedgerEntriesProvider(_currentFilter));
    final warehouses = ref.watch(inventoryWarehousesProvider).value ?? const [];
    final hasFilter =
        _productId != null ||
        _warehouseId != null ||
        _selectedType != null ||
        _selectedDay != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل حركات المخزون'),
        leading: const InventoryBackButton(),
        actions: <Widget>[
          IconButton(
            tooltip: 'تصفية بالتاريخ',
            icon: const Icon(LucideIcons.search),
            onPressed: _pickDay,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.card,
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        _LedgerFilterChip(
                          label: 'الكل',
                          selected: _selectedType == null,
                          onTap: () => setState(() => _selectedType = null),
                        ),
                        for (final type in StockMovementType.values) ...[
                          const SizedBox(width: AppSpacing.sm),
                          _LedgerFilterChip(
                            label: type.arabicLabel,
                            selected: _selectedType == type,
                            onTap: () => setState(() => _selectedType = type),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (warehouses.length > 1 || _warehouseId != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: <Widget>[
                          _LedgerFilterChip(
                            label: 'كل المخازن',
                            selected: _warehouseId == null,
                            onTap: () => setState(() => _warehouseId = null),
                          ),
                          for (final w in warehouses) ...[
                            const SizedBox(width: AppSpacing.sm),
                            _LedgerFilterChip(
                              label: w.name,
                              selected: _warehouseId == w.id,
                              onTap: () => setState(() => _warehouseId = w.id),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (_productId != null || _selectedDay != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: <Widget>[
                        if (_productId != null)
                          InputChip(
                            label: Text(
                              'المنتج: ${_productName ?? '#$_productId'}',
                            ),
                            onDeleted: () {
                              setState(() {
                                _productId = null;
                                _productName = null;
                              });
                            },
                          ),
                        if (_selectedDay != null)
                          InputChip(
                            label: Text(
                              'التاريخ: ${IsoDate.formatDate(_selectedDay!)}',
                            ),
                            onDeleted: () {
                              setState(() {
                                _selectedDay = null;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: ledgerAsync.when(
              loading: () => const SingleChildScrollView(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.receiptText,
                  title: 'جاري تحميل سجل الحركات...',
                ),
              ),
              error: (error, _) => SingleChildScrollView(
                padding: AppSpacing.pagePadding,
                child: EmptyStateView(
                  icon: LucideIcons.alertTriangle,
                  title: 'تعذر تحميل سجل الحركات',
                  description: error is AppFailure
                      ? error.message
                      : AppErrorMessages.unexpected,
                  actionLabel: 'إعادة المحاولة',
                  actionIcon: LucideIcons.refreshCw,
                  onAction: () => ref.invalidate(
                    stockLedgerEntriesProvider(_currentFilter),
                  ),
                ),
              ),
              data: (entries) {
                if (entries.isEmpty) {
                  return SingleChildScrollView(
                    padding: AppSpacing.pagePadding,
                    child: hasFilter
                        ? EmptyStateView(
                            icon: LucideIcons.search,
                            title: 'لا توجد حركات مطابقة',
                            description: 'جرّب تغيير نوع الحركة أو المخزن أو التاريخ أو مسح التصفية.',
                            actionLabel: 'عرض كل الحركات',
                            actionIcon: LucideIcons.rotateCcw,
                            onAction: _resetFilters,
                          )
                        : const EmptyStateView(
                            icon: LucideIcons.receiptText,
                            title: 'لا توجد حركات مخزون بعد',
                            description: 'ستظهر هنا حركات الرصيد الافتتاحي والتوريد والتصريف والتحويلات والمبيعات.',
                          ),
                  );
                }

                return ListView.separated(
                  padding: AppSpacing.pagePadding,
                  itemCount: entries.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return _StockLedgerCard(
                      entry: entry,
                      isReversing: _reversingMovementIds.contains(entry.id),
                      onTap: () => _openDetails(entry),
                      onReverse: () => _reverseEntry(entry),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerFilterChip extends StatelessWidget {
  const _LedgerFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppColors.primarySurface,
      backgroundColor: AppColors.card,
      side: BorderSide(
        color: selected ? AppColors.primary : AppColors.border,
        width: 1,
      ),
      labelStyle: AppTypography.labelMedium.copyWith(
        color: selected ? AppColors.primary : AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _StockLedgerCard extends StatelessWidget {
  const _StockLedgerCard({
    required this.entry,
    required this.isReversing,
    required this.onTap,
    required this.onReverse,
  });

  final StockLedgerEntry entry;
  final bool isReversing;
  final VoidCallback onTap;
  final VoidCallback onReverse;

  @override
  Widget build(BuildContext context) {
    final timestampText =
        '${IsoDate.formatDate(entry.occurredAt)}  ${IsoDate.formatTimeHm(entry.occurredAt)}';
    final attachments = entry.effectiveAttachments;
    final warehouseText = entry.targetWarehouseName != null
        ? 'من ${entry.warehouseName} إلى ${entry.targetWarehouseName}'
        : entry.warehouseName;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: <Widget>[
                    StockMovementTypeBadge(type: entry.movementType),
                    if (entry.movementType != StockMovementType.transfer)
                      MovementDirectionBadge(direction: entry.direction),
                    LedgerStatusBadge(status: entry.status),
                  ],
                ),
              ),
              const Icon(
                LucideIcons.chevronLeft,
                size: 16,
                color: AppColors.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (final line in entry.lines) ...[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    line.productName ?? '#${line.productId}',
                    style: AppTypography.titleMedium,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '${line.quantity.toDisplayString()} ${line.unitName ?? ''}'
                      .trim(),
                  style: AppTypography.numericMedium,
                ),
              ],
            ),
            if (line.lineDescription != null &&
                line.lineDescription!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  line.lineDescription!,
                  style: AppTypography.bodySmall,
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            'المخزن: $warehouseText',
            style: AppTypography.bodySmall.copyWith(color: AppColors.primary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'التاريخ والوقت: $timestampText',
            style: AppTypography.asTabular(AppTypography.bodySmall),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'المستخدم: ${entry.createdByDisplayName}',
            style: AppTypography.bodySmall,
          ),
          if (entry.documentNumber != null &&
              entry.documentNumber!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'رقم المستند: ${entry.documentNumber}',
              style: AppTypography.asTabular(AppTypography.bodySmall),
            ),
          ],
          if (entry.description != null &&
              entry.description!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'الوصف: ${entry.description}',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (entry.reversedId != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'عكس للحركة #${entry.reversedId}',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.warning,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (entry.reversedByMovementId != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'عُكست بالحركة #${entry.reversedByMovementId}',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (attachments.length == 1) ...[
            const SizedBox(height: AppSpacing.md),
            DocumentAttachmentField.posted(attachment: attachments.first),
          ] else if (attachments.length > 1) ...[
            const SizedBox(height: AppSpacing.md),
            MultiDocumentAttachmentField.posted(attachments: attachments),
          ],
          if (entry.canBeReversed) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(
              label: 'عكس الحركة',
              icon: LucideIcons.rotateCcw,
              isLoading: isReversing,
              onPressed: onReverse,
            ),
          ],
        ],
      ),
    );
  }
}
