import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/cash_ledger_entry.dart';
import '../../domain/entities/cash_transaction_type.dart';
import '../cashbox_routes.dart';
import '../providers/cashbox_providers.dart';
import '../widgets/cash_ledger_entry_card.dart';
import '../widgets/cashbox_back_button.dart';
import 'bank_deposit_screen.dart';
import 'cash_expense_screen.dart';
import 'cash_opening_screen.dart';

/// Primary Cashbox tab (`/cashbox`): current balance hero card (`#2563EB`),
/// action buttons (`مصروف جديد`, `إيداع بنكي`, and `رصيد افتتاحي` when unset),
/// type/day filters, and chronological ledger with documented reversals.
class CashboxScreen extends ConsumerStatefulWidget {
  const CashboxScreen({super.key});

  @override
  ConsumerState<CashboxScreen> createState() => _CashboxScreenState();
}

class _CashboxScreenState extends ConsumerState<CashboxScreen> {
  final Set<int> _reversingIds = <int>{};

  Future<void> _openActionScreen(
    String routePath,
    WidgetBuilder fallbackBuilder,
  ) async {
    await pushCashboxScreen<Object?>(
      context,
      routePath: routePath,
      fallbackBuilder: fallbackBuilder,
    );
    if (!mounted) return;
    invalidateCashboxProviders(ref);
  }

  Future<void> _pickDayFilter(DateTime? currentDay) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDay ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('ar'),
    );
    if (picked == null || !mounted) return;
    ref.read(cashLedgerFilterProvider.notifier).setDay(picked);
  }

  Future<void> _confirmAndReverse(CashLedgerEntry entry) async {
    if (_reversingIds.contains(entry.id)) return;

    final confirmed = await ConfirmActionDialog.show(
      context,
      title: 'عكس وتصحيح العملية',
      message:
          'سيتم تسجيل حركة تصحيح عكسية بمبلغ ${entry.amount.format()} دون حذف السجل الأصلي. هل تريد المتابعة؟',
      confirmLabel: 'تأكيد',
      cancelLabel: 'إلغاء',
      isDestructive: true,
      icon: LucideIcons.rotateCcw,
    );
    if (!confirmed || !mounted) return;

    setState(() => _reversingIds.add(entry.id));
    try {
      await ref.read(cashLedgerProvider.notifier).reverseEntry(entry);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('تم عكس العملية وتسجيل حركة التصحيح.')),
        );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text(AppErrorMessages.transactionAborted)),
        );
    } finally {
      if (mounted) {
        setState(() => _reversingIds.remove(entry.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final balanceAsync = ref.watch(cashBalanceProvider);
    final hasOpeningAsync = ref.watch(hasCashOpeningBalanceProvider);
    final ledgerAsync = ref.watch(cashLedgerProvider);
    final filter = ref.watch(cashLedgerFilterProvider);
    final filterNotifier = ref.read(cashLedgerFilterProvider.notifier);

    final showOpeningButton = hasOpeningAsync.maybeWhen(
      data: (hasOpening) => !hasOpening,
      orElse: () => false,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('الخزنة'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: () => invalidateCashboxProviders(ref),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CurrentBalanceCard(
                    balanceAsync: balanceAsync,
                    hasOpeningAsync: hasOpeningAsync,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: SecondaryButton(
                          key: const ValueKey<String>(
                            'cashbox-new-expense-button',
                          ),
                          label: 'مصروف جديد',
                          icon: LucideIcons.arrowUpRight,
                          isFullWidth: true,
                          onPressed: () => _openActionScreen(
                            CashboxRoutes.newExpense,
                            (_) => const CashExpenseScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: SecondaryButton(
                          key: const ValueKey<String>(
                            'cashbox-bank-deposit-button',
                          ),
                          label: 'إيداع بنكي',
                          icon: LucideIcons.landmark,
                          isFullWidth: true,
                          onPressed: () => _openActionScreen(
                            CashboxRoutes.newBankDeposit,
                            (_) => const BankDepositScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (showOpeningButton) ...[
                    const SizedBox(height: AppSpacing.sm),
                    PrimaryButton(
                      key: const ValueKey<String>('cashbox-opening-button'),
                      label: 'رصيد افتتاحي',
                      icon: LucideIcons.wallet,
                      isFullWidth: true,
                      onPressed: () => _openActionScreen(
                        CashboxRoutes.opening,
                        (_) => const CashOpeningScreen(),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'سجل حركات الخزنة',
                          style: AppTypography.titleLarge,
                        ),
                      ),
                      if (filter.day != null)
                        TextButton.icon(
                          onPressed: () => filterNotifier.setDay(null),
                          icon: const Icon(LucideIcons.x, size: 16),
                          label: Text(IsoDate.formatDate(filter.day!)),
                        )
                      else
                        TextButton.icon(
                          onPressed: () => _pickDayFilter(filter.day),
                          icon: const Icon(LucideIcons.calendar, size: 16),
                          label: const Text('تاريخ'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _LedgerFilterChip(
                          label: 'الكل',
                          selected: filter.type == null,
                          onSelected: () => filterNotifier.setType(null),
                        ),
                        for (final type in CashTransactionType.values) ...[
                          const SizedBox(width: AppSpacing.sm),
                          _LedgerFilterChip(
                            label: type.arabicLabel,
                            selected: filter.type == type,
                            onSelected: () => filterNotifier.setType(type),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          ...ledgerAsync.when(
            loading: () => const [
              SliverPadding(
                padding: AppSpacing.pagePadding,
                sliver: SliverToBoxAdapter(
                  child: EmptyStateView(
                    icon: LucideIcons.wallet,
                    title: 'جاري تحميل سجل الخزنة...',
                  ),
                ),
              ),
            ],
            error: (error, _) => [
              SliverPadding(
                padding: AppSpacing.pagePadding,
                sliver: SliverToBoxAdapter(
                  child: EmptyStateView(
                    icon: LucideIcons.alertTriangle,
                    title: 'تعذر تحميل سجل الخزنة',
                    description: error is AppFailure
                        ? error.message
                        : AppErrorMessages.unexpected,
                    actionLabel: 'إعادة المحاولة',
                    actionIcon: LucideIcons.refreshCw,
                    onAction: () => invalidateCashboxProviders(ref),
                  ),
                ),
              ),
            ],
            data: (entries) {
              if (entries.isEmpty) {
                return [
                  SliverPadding(
                    padding: AppSpacing.pagePadding,
                    sliver: SliverToBoxAdapter(
                      child: filter.hasActiveFilter
                          ? EmptyStateView(
                              icon: LucideIcons.search,
                              title: 'لا توجد حركات مطابقة',
                              description:
                                  'جرّب تغيير نوع الحركة أو مسح فلتر التاريخ.',
                              actionLabel: 'إعادة ضبط التصفية',
                              actionIcon: LucideIcons.rotateCcw,
                              onAction: filterNotifier.reset,
                            )
                          : EmptyStateView(
                              icon: LucideIcons.wallet,
                              title: 'لا توجد حركات في الخزنة بعد',
                              description: 'ابدأ بتسجيل الرصيد الافتتاحي أو نفّذ عمليات البيع والمصروفات.',
                              actionLabel: showOpeningButton
                                  ? 'تسجيل رصيد افتتاحي'
                                  : null,
                              actionIcon: showOpeningButton
                                  ? LucideIcons.wallet
                                  : null,
                              onAction: showOpeningButton
                                  ? () => _openActionScreen(
                                      CashboxRoutes.opening,
                                      (_) => const CashOpeningScreen(),
                                    )
                                  : null,
                            ),
                    ),
                  ),
                ];
              }

              final hasMore = entries.length >= filter.limit;
              return [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  sliver: SliverList.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return CashLedgerEntryCard(
                        key: ValueKey<int>(entry.id),
                        entry: entry,
                        isReversing: _reversingIds.contains(entry.id),
                        onReverse: () => _confirmAndReverse(entry),
                      );
                    },
                  ),
                ),
                if (hasMore)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.xl,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: SecondaryButton(
                        label: 'عرض المزيد',
                        icon: LucideIcons.chevronDown,
                        isFullWidth: true,
                        onPressed: filterNotifier.loadMore,
                      ),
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

class _CurrentBalanceCard extends StatelessWidget {
  const _CurrentBalanceCard({
    required this.balanceAsync,
    required this.hasOpeningAsync,
  });

  final AsyncValue<Money> balanceAsync;
  final AsyncValue<bool> hasOpeningAsync;

  @override
  Widget build(BuildContext context) {
    final balanceText = balanceAsync.when(
      data: (balance) => balance.format(),
      loading: () => '...',
      error: (_, _) => 'تعذر التحميل',
    );
    final showOpeningHint = hasOpeningAsync.maybeWhen(
      data: (hasOpening) => !hasOpening,
      orElse: () => false,
    );

    return AppCard(
      key: const ValueKey<String>('cashbox-balance-card'),
      backgroundColor: AppColors.primary,
      borderColor: AppColors.primary,
      borderRadius: AppSpacing.cardRadiusLarge,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppSpacing.sm),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  LucideIcons.wallet,
                  size: 20,
                  color: AppColors.onPrimary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'رصيد الخزنة الحالي',
                  style: AppTypography.titleMedium.copyWith(
                    color: AppColors.onPrimary.withValues(alpha: 0.92),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            balanceText,
            style: AppTypography.numericLarge.copyWith(
              color: AppColors.onPrimary,
              fontSize: 28,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            showOpeningHint
                ? 'لم يُسجّل الرصيد الافتتاحي بعد • العملة: الريال اليمني (YER)'
                : 'العملة: الريال اليمني (YER)',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.onPrimary.withValues(alpha: 0.85),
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
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      selectedColor: AppColors.primarySurface,
      backgroundColor: AppColors.card,
      side: BorderSide(
        color: selected ? AppColors.primary : AppColors.border,
        width: selected ? 1.5 : 1,
      ),
      labelStyle: AppTypography.labelMedium.copyWith(
        color: selected ? AppColors.primary : AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}
