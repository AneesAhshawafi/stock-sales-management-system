import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/product_stock_summary.dart';
import '../../domain/entities/warehouse.dart';
import '../providers/inventory_providers.dart';
import 'stock_issue_screen.dart';
import 'stock_ledger_screen.dart';
import 'stock_opening_screen.dart';
import 'stock_receipt_screen.dart';
import 'stock_transfer_screen.dart';

/// Main inventory tab (`/stock`) displaying active warehouse switcher, top
/// available-quantities summary, product balances, search, and stock actions.
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(inventorySearchQueryProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Future<void> _showCreateWarehouseDialog() async {
    final created = await showDialog<Warehouse>(
      context: context,
      builder: (dialogContext) => _WarehouseNameDialog(
        title: 'إضافة مخزن جديد',
        hintText: 'مثال: مخزن الفرع الثاني',
        onSubmit: (rawName) async {
          final useCase = await ref.read(createWarehouseUseCaseProvider.future);
          return useCase(rawName);
        },
      ),
    );
    if (created == null || !mounted) return;
    ref.read(warehousesVersionProvider.notifier).bump();
    ref
        .read(selectedInventoryWarehouseIdProvider.notifier)
        .setWarehouse(created.id);
    invalidateInventoryProviders(ref);
    AppSnackBarFeedback.showSuccess(
      context,
      'تم إنشاء المخزن «${created.name}» بنجاح.',
    );
  }

  Future<void> _showRenameWarehouseDialog(Warehouse current) async {
    final renamed = await showDialog<Warehouse>(
      context: context,
      builder: (dialogContext) => _WarehouseNameDialog(
        title: 'تعديل اسم المخزن',
        initialName: current.name,
        onSubmit: (rawName) async {
          final useCase = await ref.read(renameWarehouseUseCaseProvider.future);
          return useCase(warehouseId: current.id, rawName: rawName);
        },
      ),
    );
    if (renamed == null || !mounted) return;
    ref.read(warehousesVersionProvider.notifier).bump();
    invalidateInventoryProviders(ref);
    AppSnackBarFeedback.showSuccess(
      context,
      'تم تحديث اسم المخزن إلى «${renamed.name}».',
    );
  }

  @override
  Widget build(BuildContext context) {
    final searchQuery = ref.watch(inventorySearchQueryProvider);
    final searchNotifier = ref.read(inventorySearchQueryProvider.notifier);
    final selectedWarehouseId = ref.watch(selectedInventoryWarehouseIdProvider);
    final warehousesAsync = ref.watch(inventoryWarehousesProvider);
    final summariesAsync = ref.watch(stockSummariesProvider);
    final lowStockAlertsEnabled =
        ref.watch(enableLowStockAlertsProvider).value ?? true;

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

    Warehouse currentWarehouse = warehouses.first;
    for (final w in warehouses) {
      if (w.id == selectedWarehouseId) {
        currentWarehouse = w;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('المخزون')),
      body: CustomScrollView(
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.card,
                border: Border(
                  bottom: BorderSide(color: AppColors.border, width: 1),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(
                      height: 40,
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            LucideIcons.warehouse,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                key: const Key('inventory_warehouse_selector'),
                                value: currentWarehouse.id,
                                isDense: true,
                                isExpanded: true,
                                items: warehouses
                                    .map(
                                      (w) => DropdownMenuItem<int>(
                                        value: w.id,
                                        child: Text(
                                          w.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.titleSmall,
                                        ),
                                      ),
                                    )
                                    .toList(growable: false),
                                onChanged: (nextId) {
                                  if (nextId == null) return;
                                  ref
                                      .read(
                                        selectedInventoryWarehouseIdProvider
                                            .notifier,
                                      )
                                      .setWarehouse(nextId);
                                },
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'تعديل اسم المخزن',
                            icon: const Icon(LucideIcons.pencil, size: 18),
                            onPressed: () =>
                                _showRenameWarehouseDialog(currentWarehouse),
                          ),
                          IconButton(
                            key: const Key('add_warehouse_button'),
                            tooltip: 'إضافة مخزن جديد',
                            icon: const Icon(
                              LucideIcons.plus,
                              size: 20,
                              color: AppColors.primary,
                            ),
                            onPressed: _showCreateWarehouseDialog,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      key: const Key('inventory_search_field'),
                      controller: _searchController,
                      onChanged: searchNotifier.setQuery,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'ابحث باسم المنتج...',
                        prefixIcon: const Icon(
                          LucideIcons.search,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                        suffixIcon: searchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'مسح البحث',
                                icon: const Icon(LucideIcons.x, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  searchNotifier.clear();
                                },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: PrimaryButton(
                            label: 'توريد',
                            icon: LucideIcons.packagePlus,
                            isFullWidth: true,
                            onPressed: () =>
                                _openScreen(const StockReceiptScreen()),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: SecondaryButton(
                            label: 'تصريف',
                            icon: LucideIcons.packageMinus,
                            isFullWidth: true,
                            onPressed: () =>
                                _openScreen(const StockIssueScreen()),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: SecondaryButton(
                            label: 'تحويل مخزني',
                            icon: LucideIcons.arrowLeftRight,
                            isFullWidth: true,
                            onPressed: () =>
                                _openScreen(const StockTransferScreen()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: SecondaryButton(
                            label: 'رصيد افتتاحي',
                            icon: LucideIcons.boxes,
                            isFullWidth: true,
                            onPressed: () =>
                                _openScreen(const StockOpeningScreen()),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: SecondaryButton(
                            label: 'سجل الحركات',
                            icon: LucideIcons.receiptText,
                            isFullWidth: true,
                            onPressed: () => _openScreen(
                              StockLedgerScreen(
                                initialWarehouseId: currentWarehouse.id,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          ...summariesAsync.when(
            loading: () => <Widget>[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: AppSpacing.pagePadding,
                  child: EmptyStateView(
                    icon: LucideIcons.boxes,
                    title: 'جاري تحميل أرصدة المخزون...',
                  ),
                ),
              ),
            ],
            error: (error, _) => <Widget>[
              SliverToBoxAdapter(
                child: Padding(
                  padding: AppSpacing.pagePadding,
                  child: EmptyStateView(
                    icon: LucideIcons.alertTriangle,
                    title: 'تعذر تحميل المخزون',
                    description: error is AppFailure
                        ? error.message
                        : AppErrorMessages.unexpected,
                    actionLabel: 'إعادة المحاولة',
                    actionIcon: LucideIcons.refreshCw,
                    onAction: () => ref.invalidate(stockSummariesProvider),
                  ),
                ),
              ),
            ],
            data: (summaries) {
              if (summaries.isEmpty) {
                return <Widget>[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: AppSpacing.pagePadding,
                      child: searchQuery.trim().isNotEmpty
                          ? EmptyStateView(
                              icon: LucideIcons.search,
                              title: 'لا توجد منتجات مطابقة',
                              description:
                                  'جرّب تعديل نص البحث للعثور على المنتج.',
                              actionLabel: 'مسح البحث',
                              actionIcon: LucideIcons.rotateCcw,
                              onAction: () {
                                _searchController.clear();
                                searchNotifier.clear();
                              },
                            )
                          : const EmptyStateView(
                              icon: LucideIcons.boxes,
                              title: 'لا توجد منتجات نشطة',
                              description: 'أضف منتجات من شاشة المنتجات للبدء في متابعة المخزون.',
                            ),
                    ),
                  ),
                ];
              }

              return <Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      0,
                    ),
                    child: _AvailableQuantitiesStrip(
                      warehouseName: currentWarehouse.name,
                      summaries: summaries,
                      showLowStockAlerts: lowStockAlertsEnabled,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  sliver: SliverList.separated(
                    itemCount: summaries.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (context, index) {
                      final summary = summaries[index];
                      return _ProductStockCard(
                        summary: summary,
                        showLowStockAlerts: lowStockAlertsEnabled,
                        onTap: () => _openScreen(
                          StockLedgerScreen(
                            initialProductId: summary.productId,
                            initialProductName: summary.productName,
                            initialWarehouseId: currentWarehouse.id,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ];
            },
          ),
        ],
      ),
    );
  }
}

class _AvailableQuantitiesStrip extends StatelessWidget {
  const _AvailableQuantitiesStrip({
    required this.warehouseName,
    required this.summaries,
    this.showLowStockAlerts = true,
  });

  final String warehouseName;
  final List<ProductStockSummary> summaries;
  final bool showLowStockAlerts;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('inventory_available_quantities_strip'),
      backgroundColor: AppColors.primarySurface,
      borderColor: AppColors.primary.withValues(alpha: 0.25),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Text(
            'المتوفر:',
            style: AppTypography.labelMedium.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < summaries.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.sm),
                    Builder(
                      builder: (context) {
                        final highlightLow =
                            showLowStockAlerts && summaries[i].isLowStock;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.controlRadius,
                            ),
                            border: Border.all(
                              color: highlightLow
                                  ? AppColors.warning
                                  : AppColors.border,
                            ),
                          ),
                          child: Text(
                            '${summaries[i].productName} • ${summaries[i].currentBalance.toDisplayString()} ${summaries[i].unitName}',
                            style:
                                AppTypography.asTabular(
                                  AppTypography.labelSmall,
                                ).copyWith(
                                  color: highlightLow
                                      ? AppColors.warning
                                      : AppColors.textPrimary,
                                ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductStockCard extends StatelessWidget {
  const _ProductStockCard({
    required this.summary,
    required this.onTap,
    this.showLowStockAlerts = true,
  });

  final ProductStockSummary summary;
  final VoidCallback onTap;
  final bool showLowStockAlerts;

  @override
  Widget build(BuildContext context) {
    final highlightLow = showLowStockAlerts && summary.isLowStock;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  summary.productName,
                  style: AppTypography.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SemanticBadge(
                label: summary.productType.labelAr,
                icon: summary.productType == ProductType.saleable
                    ? LucideIcons.shoppingCart
                    : LucideIcons.package,
                tone: summary.productType == ProductType.saleable
                    ? SemanticTone.info
                    : SemanticTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Text(
                'الرصيد الحالي:',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '${summary.currentBalance.toDisplayString()} ${summary.unitName}',
                  style: AppTypography.numericMedium.copyWith(
                    color: highlightLow
                        ? AppColors.warning
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (highlightLow ||
              !summary.hasOpeningBalance ||
              summary.lowStockThreshold != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (highlightLow) const SemanticBadge.lowStock(),
                if (!summary.hasOpeningBalance)
                  const SemanticBadge(
                    label: 'بدون رصيد افتتاحي',
                    icon: LucideIcons.alertTriangle,
                    tone: SemanticTone.neutral,
                  ),
                if (summary.lowStockThreshold != null)
                  Text(
                    'حد التنبيه: ${summary.lowStockThreshold!.toDisplayString()} ${summary.unitName}',
                    style: AppTypography.asTabular(AppTypography.bodySmall),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _WarehouseNameDialog extends StatefulWidget {
  const _WarehouseNameDialog({
    required this.title,
    required this.onSubmit,
    this.initialName = '',
    this.hintText,
  });

  final String title;
  final String initialName;
  final String? hintText;
  final Future<Warehouse> Function(String rawName) onSubmit;

  @override
  State<_WarehouseNameDialog> createState() => _WarehouseNameDialogState();
}

class _WarehouseNameDialogState extends State<_WarehouseNameDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorText = null;
    });
    try {
      final result = await widget.onSubmit(_controller.text);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = AppErrorMessages.transactionAborted;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        enabled: !_isSaving,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'اسم المخزن',
          hintText: widget.hintText,
          errorText: _errorText,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _submit,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
