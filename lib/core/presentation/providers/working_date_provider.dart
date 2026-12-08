import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';

/// Holds the session-scoped central working date chosen on the Home screen.
///
/// Resets automatically to today's actual date whenever the app launches.
class CentralWorkingDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = ref.read(clockProvider).now();
    return DateTime(now.year, now.month, now.day);
  }

  void setDate(DateTime date) {
    state = DateTime(date.year, date.month, date.day);
  }

  void resetToToday() {
    final now = ref.read(clockProvider).now();
    state = DateTime(now.year, now.month, now.day);
  }

  /// Combines the selected central working date with the current wall-clock
  /// time so operations recorded on the chosen day preserve chronological order.
  DateTime effectiveDateTime() {
    final now = ref.read(clockProvider).now();
    return DateTime(
      state.year,
      state.month,
      state.day,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
    );
  }
}

final centralWorkingDateProvider =
    NotifierProvider<CentralWorkingDateNotifier, DateTime>(
      CentralWorkingDateNotifier.new,
    );
