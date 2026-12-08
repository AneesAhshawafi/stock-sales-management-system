import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/operation_date_reminder_banner.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

void main() {
  test('CentralWorkingDateNotifier initializes to today, preserves time, and resets cleanly', () {
    final fixedNow = DateTime(2026, 12, 8, 14, 25, 30, 123);
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(_FixedClock(fixedNow))],
    );
    addTearDown(container.dispose);

    expect(container.read(centralWorkingDateProvider), DateTime(2026, 12, 8));

    container
        .read(centralWorkingDateProvider.notifier)
        .setDate(DateTime(2026, 12, 3, 22, 10));
    expect(container.read(centralWorkingDateProvider), DateTime(2026, 12, 3));
    expect(
      container.read(centralWorkingDateProvider.notifier).effectiveDateTime(),
      DateTime(2026, 12, 3, 14, 25, 30, 123),
    );

    container.read(centralWorkingDateProvider.notifier).resetToToday();
    expect(container.read(centralWorkingDateProvider), DateTime(2026, 12, 8));
  });

  testWidgets(
    'OperationDateReminderBanner renders active/different date alerts and hides when disabled in settings',
    (tester) async {
      final fixedToday = DateTime(2026, 12, 8, 9, 0);
      var pickTapped = 0;
      var resetTapped = 0;
      var reminderEnabled = true;

      Widget buildWidget(DateTime selectedDate) {
        return ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(_FixedClock(fixedToday)),
            enableOperationDateReminderProvider.overrideWith(
              (ref) async => reminderEnabled,
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: AppTheme.light,
            home: Scaffold(
              body: OperationDateReminderBanner(
                selectedDate: selectedDate,
                onPickDate: () => pickTapped++,
                onResetToToday: () => resetTapped++,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildWidget(DateTime(2026, 12, 5)));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('تاريخ العملية مختلف عن اليوم (2026-12-05)'),
        findsOneWidget,
      );
      await tester.tap(find.text('تغيير التاريخ'));
      await tester.tap(find.text('اليوم'));
      expect(pickTapped, 1);
      expect(resetTapped, 1);

      // When disabled in settings, banner renders nothing.
      reminderEnabled = false;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(OperationDateReminderBanner)),
      );
      container.invalidate(enableOperationDateReminderProvider);
      await tester.pumpAndSettle();
      expect(find.text('تغيير التاريخ'), findsNothing);
    },
  );
}
