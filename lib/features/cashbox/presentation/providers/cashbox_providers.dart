import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';

import '../../domain/entities/cash_ledger_entry.dart';
import '../../domain/entities/cash_transaction_type.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Active filter and pagination state for [CashboxScreen].
class CashLedgerFilter {
  const CashLedgerFilter({this.type, this.day, this.limit = 50});

  static const int defaultPageSize = 50;

  final CashTransactionType? type;
  final DateTime? day;
  final int limit;

  bool get hasActiveFilter => type != null || day != null;

  CashLedgerFilter copyWith({
    CashTransactionType? type,
    bool clearType = false,
    DateTime? day,
    bool clearDay = false,
    int? limit,
  }) {
    return CashLedgerFilter(
      type: clearType ? null : (type ?? this.type),
      day: clearDay ? null : (day ?? this.day),
      limit: limit ?? this.limit,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CashLedgerFilter &&
            other.type == type &&
            other.day == day &&
            other.limit == limit);
  }

  @override
  int get hashCode => Object.hash(type, day, limit);
}

class CashLedgerFilterNotifier extends Notifier<CashLedgerFilter> {
  @override
  CashLedgerFilter build() => const CashLedgerFilter();

  void setType(CashTransactionType? type) {
    state = state.copyWith(
      type: type,
      clearType: type == null,
      limit: CashLedgerFilter.defaultPageSize,
    );
  }

  void setDay(DateTime? day) {
    state = state.copyWith(
      day: day,
      clearDay: day == null,
      limit: CashLedgerFilter.defaultPageSize,
    );
  }

  void loadMore() {
    state = state.copyWith(
      limit: state.limit + CashLedgerFilter.defaultPageSize,
    );
  }

  void reset() {
    state = const CashLedgerFilter();
  }
}

final cashLedgerFilterProvider =
    NotifierProvider<CashLedgerFilterNotifier, CashLedgerFilter>(
      CashLedgerFilterNotifier.new,
    );

/// Current cashbox balance derived from posted & reversed ledger entries.
final cashBalanceProvider = FutureProvider<Money>((ref) async {
  ref.watch(cashboxVersionProvider);
  final getBalance = await ref.watch(
    getCurrentCashBalanceUseCaseProvider.future,
  );
  return getBalance();
}, retry: _noRetry);

/// Whether the single cashbox opening balance has been recorded.
final hasCashOpeningBalanceProvider = FutureProvider<bool>((ref) async {
  ref.watch(cashboxVersionProvider);
  final hasOpening = await ref.watch(
    hasCashOpeningBalanceUseCaseProvider.future,
  );
  return hasOpening();
}, retry: _noRetry);

/// Chronological cashbox ledger entries matching [cashLedgerFilterProvider].
class CashLedgerNotifier extends AsyncNotifier<List<CashLedgerEntry>> {
  @override
  Future<List<CashLedgerEntry>> build() async {
    ref.watch(cashboxVersionProvider);
    final filter = ref.watch(cashLedgerFilterProvider);
    final getLedger = await ref.watch(getCashLedgerUseCaseProvider.future);
    return getLedger(type: filter.type, day: filter.day, limit: filter.limit);
  }

  /// Atomically reverses [entry] and refreshes all cashbox state providers.
  Future<CashLedgerEntry> reverseEntry(
    CashLedgerEntry entry, {
    String? reason,
  }) async {
    final reverseUseCase = await ref.read(
      reverseCashTransactionUseCaseProvider.future,
    );
    final correction = await reverseUseCase(
      transactionId: entry.id,
      reason: reason,
    );
    invalidateCashboxReadState(ref);
    return correction;
  }
}

final cashLedgerProvider =
    AsyncNotifierProvider<CashLedgerNotifier, List<CashLedgerEntry>>(
      CashLedgerNotifier.new,
      retry: _noRetry,
    );

/// Provides full chronological details and multi-attachments for a single cash
/// transaction by `transactionId`.
final cashTransactionDetailsProvider =
    FutureProvider.family<CashLedgerEntry?, int>((ref, transactionId) async {
      ref.watch(cashboxVersionProvider);
      final getDetails = await ref.watch(
        getCashTransactionDetailsUseCaseProvider.future,
      );
      return getDetails(transactionId);
    }, retry: _noRetry);

/// Invalidates all cashbox read providers after any cashbox write or reversal.
void invalidateCashboxReadState(Ref ref) {
  ref.read(cashboxVersionProvider.notifier).bump();
  ref.invalidate(cashBalanceProvider);
  ref.invalidate(hasCashOpeningBalanceProvider);
  ref.invalidate(cashLedgerProvider);
  ref.invalidate(cashTransactionDetailsProvider);
}

/// Invalidates all cashbox read providers from a UI [WidgetRef].
void invalidateCashboxProviders(WidgetRef ref) {
  ref.read(cashboxVersionProvider.notifier).bump();
  ref.invalidate(cashBalanceProvider);
  ref.invalidate(hasCashOpeningBalanceProvider);
  ref.invalidate(cashLedgerProvider);
  ref.invalidate(cashTransactionDetailsProvider);
}
