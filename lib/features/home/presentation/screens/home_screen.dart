import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/shell/app_shell_scaffold.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';

import '../../domain/entities/home_dashboard_summary.dart';
import '../providers/home_controller.dart';

/// Primary Home tab (`/`): Cashbox balance `#2563EB` card, active products count,
/// amber `#D97706` low-stock alerts (`مخزون منخفض`), 5 quick shortcuts, and
/// `المزيد` menu action.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(homeControllerProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'القائمة الجانبية',
          icon: const Icon(LucideIcons.panelRightOpen),
          onPressed: () => AppShellScaffold.openDrawer(context),
        ),
        title: const Text('الرئيسية'),
        actions: <Widget>[
          IconButton(
            tooltip: 'المزيد',
            icon: const Icon(LucideIcons.menu),
            onPressed: () => context.push(AppRoutes.more),
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Padding(
          padding: AppSpacing.pagePadding,
          child: EmptyStateView(
            icon: LucideIcons.alertTriangle,
            title: 'تعذر تحميل ملخص الرئيسية',
            description: error is AppFailure
                ? error.message
                : AppErrorMessages.unexpected,
            actionLabel: 'إعادة المحاولة',
            onAction: () => ref.read(homeControllerProvider.notifier).refresh(),
          ),
        ),
        data: (summary) => RefreshIndicator(
          onRefresh: () => ref.read(homeControllerProvider.notifier).refresh(),
          child: _HomeContent(summary: summary),
        ),
      ),
    );
  }
}

class _HomeContent extends ConsumerWidget {
  const _HomeContent({required this.summary});

  final HomeDashboardSummary summary;

  Future<void> _pickCentralDate(
    BuildContext context,
    WidgetRef ref,
    DateTime currentDate,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null) return;
    ref.read(centralWorkingDateProvider.notifier).setDate(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workingDate = ref.watch(centralWorkingDateProvider);
    final now = ref.watch(clockProvider).now();
    final isDifferentFromToday =
        workingDate.year != now.year ||
        workingDate.month != now.month ||
        workingDate.day != now.day;

    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        if (summary.enableCentralWorkingDate) ...<Widget>[
          _CentralWorkingDateCard(
            workingDate: workingDate,
            isDifferentFromToday: isDifferentFromToday,
            onPickDate: () => _pickCentralDate(context, ref, workingDate),
            onResetToToday: () =>
                ref.read(centralWorkingDateProvider.notifier).resetToToday(),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        _CashboxBalanceHeroCard(summary: summary),
        const SizedBox(height: AppSpacing.md),
        _ActiveProductsCountCard(count: summary.activeProductsCount),
        const SizedBox(height: AppSpacing.lg),
        Text('اختصارات سريعة', style: AppTypography.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        const _QuickShortcutsGrid(),
        if (summary.enableLowStockAlerts &&
            summary.lowStockAlerts.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          _LowStockAlertsSection(alerts: summary.lowStockAlerts),
        ],
      ],
    );
  }
}

class _CentralWorkingDateCard extends StatelessWidget {
  const _CentralWorkingDateCard({
    required this.workingDate,
    required this.isDifferentFromToday,
    required this.onPickDate,
    required this.onResetToToday,
  });

  final DateTime workingDate;
  final bool isDifferentFromToday;
  final VoidCallback onPickDate;
  final VoidCallback onResetToToday;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('central_working_date_card'),
      backgroundColor: isDifferentFromToday
          ? AppColors.warningSurface
          : AppColors.card,
      borderColor: isDifferentFromToday ? AppColors.warning : AppColors.border,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isDifferentFromToday
                    ? LucideIcons.calendarClock
                    : LucideIcons.calendarDays,
                size: 20,
                color: isDifferentFromToday
                    ? AppColors.warning
                    : AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'تاريخ العمل للعمليات',
                      style: AppTypography.titleSmall,
                    ),
                    Text(
                      IsoDate.formatDate(workingDate),
                      style: AppTypography.numericBody.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDifferentFromToday
                            ? AppColors.warning
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              if (isDifferentFromToday)
                TextButton(
                  key: const Key('central_date_reset_button'),
                  onPressed: onResetToToday,
                  child: const Text('العودة لليوم'),
                ),
              SecondaryButton(
                key: const Key('central_date_pick_button'),
                label: 'تغيير التاريخ',
                icon: LucideIcons.calendar,
                onPressed: onPickDate,
              ),
            ],
          ),
          if (isDifferentFromToday) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'تنبيه: التاريخ المحدد يختلف عن تاريخ اليوم الفعلي، وسيُعتمد كتاريخ افتراضي للعمليات الجديدة خلال هذه الجلسة.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CashboxBalanceHeroCard extends StatelessWidget {
  const _CashboxBalanceHeroCard({required this.summary});

  final HomeDashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      backgroundColor: AppColors.primary,
      borderColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                LucideIcons.wallet,
                size: 20,
                color: AppColors.onPrimary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'رصيد الخزنة الحالي',
                  style: AppTypography.titleMedium.copyWith(
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            summary.cashBalance.format(),
            style: AppTypography.numericLarge.copyWith(
              color: AppColors.onPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              Text(
                'المستخدم النشط: ${summary.activeUserDisplayName}',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.onPrimary.withValues(alpha: 0.9),
                ),
              ),
              if (summary.lastBackupAt != null)
                Text(
                  'آخر نسخ احتياطي: ${IsoDate.formatDate(summary.lastBackupAt!)}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.onPrimary.withValues(alpha: 0.9),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActiveProductsCountCard extends StatelessWidget {
  const _ActiveProductsCountCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primarySurface,
              borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
            ),
            alignment: Alignment.center,
            child: const Icon(
              LucideIcons.package,
              size: 22,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text('المنتجات النشطة', style: AppTypography.titleMedium),
          ),
          Text(
            '$count',
            style: AppTypography.headlineSmall.copyWith(
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickShortcutsGrid extends StatelessWidget {
  const _QuickShortcutsGrid();

  @override
  Widget build(BuildContext context) {
    final shortcuts = <_QuickShortcutItem>[
      _QuickShortcutItem(
        label: 'بيع جديد',
        icon: LucideIcons.shoppingCart,
        color: AppColors.primary,
        surfaceColor: AppColors.primarySurface,
        onTap: () => context.push('/sales/new'),
      ),
      _QuickShortcutItem(
        label: 'توريد',
        icon: LucideIcons.packagePlus,
        color: AppColors.incoming,
        surfaceColor: AppColors.secondarySurface,
        onTap: () => context.push('/stock/receipt'),
      ),
      _QuickShortcutItem(
        label: 'تصريف',
        icon: LucideIcons.packageMinus,
        color: AppColors.outgoing,
        surfaceColor: AppColors.errorSurface,
        onTap: () => context.push('/stock/issue'),
      ),
      _QuickShortcutItem(
        label: 'تحويل مخزني',
        icon: LucideIcons.arrowLeftRight,
        color: AppColors.primary,
        surfaceColor: AppColors.primarySurface,
        onTap: () => context.push('/stock/transfer'),
      ),
      _QuickShortcutItem(
        label: 'مصروف',
        icon: LucideIcons.arrowUpRight,
        color: AppColors.outgoing,
        surfaceColor: AppColors.errorSurface,
        onTap: () => context.push('/cashbox/expense/new'),
      ),
      _QuickShortcutItem(
        label: 'إيداع بنكي',
        icon: LucideIcons.landmark,
        color: AppColors.outgoing,
        surfaceColor: AppColors.errorSurface,
        onTap: () => context.push('/cashbox/deposit/new'),
      ),
      _QuickShortcutItem(
        label: 'تقرير اليوم',
        icon: LucideIcons.chartColumn,
        color: AppColors.primary,
        surfaceColor: AppColors.primarySurface,
        onTap: () => context.go(AppRoutes.reports),
      ),
    ];

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        for (final item in shortcuts)
          SizedBox(
            width: 156,
            child: AppCard(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.md,
              ),
              onTap: item.onTap,
              child: Row(
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: item.surfaceColor,
                      borderRadius: BorderRadius.circular(AppSpacing.sm),
                    ),
                    alignment: Alignment.center,
                    child: Icon(item.icon, size: 18, color: item.color),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      item.label,
                      style: AppTypography.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _LowStockAlertsSection extends StatelessWidget {
  const _LowStockAlertsSection({required this.alerts});

  final List<ProductStockSummary> alerts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(
              LucideIcons.alertTriangle,
              size: 18,
              color: AppColors.warning,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text('تنبيهات انخفاض المخزون', style: AppTypography.titleMedium),
            const Spacer(),
            const SemanticBadge.lowStock(),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final item in alerts) ...<Widget>[
          AppCard(
            borderColor: AppColors.warning,
            backgroundColor: AppColors.warningSurface,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(item.productName, style: AppTypography.titleSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'الرصيد الحالي: ${item.currentBalance.toDisplayString()} ${item.unitName}',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.lowStockThreshold != null)
                  Text(
                    'الحد: ${item.lowStockThreshold!.toDisplayString()}',
                    style: AppTypography.labelMedium.copyWith(
                      color: AppColors.warning,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _QuickShortcutItem {
  const _QuickShortcutItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.surfaceColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color surfaceColor;
  final VoidCallback onTap;
}
