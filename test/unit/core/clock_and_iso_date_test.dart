import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';

class _FakeClock implements Clock {
  const _FakeClock(this.fixedNow);

  final DateTime fixedNow;

  @override
  DateTime now() => fixedNow;
}

void main() {
  group('Clock', () {
    test('SystemClock returns local DateTime near current time', () {
      const clock = SystemClock();
      final before = DateTime.now();
      final current = clock.now();
      final after = DateTime.now();

      expect(current.isUtc, isFalse);
      expect(
        current.millisecondsSinceEpoch,
        greaterThanOrEqualTo(before.millisecondsSinceEpoch),
      );
      expect(
        current.millisecondsSinceEpoch,
        lessThanOrEqualTo(after.millisecondsSinceEpoch),
      );
    });

    test('supports deterministic Clock injection', () {
      final fixed = DateTime(2026, 12, 4, 9, 15, 30, 250);
      final clock = _FakeClock(fixed);
      expect(clock.now(), fixed);
    });
  });

  group('IsoDate', () {
    test(
      'formats YYYY-MM-DD, compact YYYYMMDD, HH:mm, and fixed local timestamps',
      () {
        final dt = DateTime(2026, 3, 7, 5, 4, 9, 12);

        expect(IsoDate.formatDate(dt), '2026-03-07');
        expect(IsoDate.formatCompactDate(dt), '20260307');
        expect(IsoDate.formatTimeHm(dt), '05:04');
        expect(IsoDate.formatTimestamp(dt), '2026-03-07T05:04:09.012');
      },
    );

    test('converts UTC DateTime to local time before formatting', () {
      final utc = DateTime.utc(2026, 12, 4, 10, 30, 0, 5);
      final expectedLocal = utc.toLocal();

      expect(
        IsoDate.formatTimestamp(utc),
        IsoDate.formatTimestamp(expectedLocal),
      );
      expect(IsoDate.formatDate(utc), IsoDate.formatDate(expectedLocal));
    });

    test(
      'parses valid YYYY-MM-DD dates and rejects invalid calendar dates',
      () {
        expect(IsoDate.parseDate('2026-12-04'), DateTime(2026, 12, 4));
        expect(IsoDate.parseDate(' 2024-02-29 '), DateTime(2024, 2, 29));

        for (final invalid in [
          '',
          '2026-12-4',
          '2026/12/04',
          '2026-02-29',
          '2026-02-30',
          '2026-13-01',
          '2026-00-10',
        ]) {
          expect(
            () => IsoDate.parseDate(invalid),
            throwsFormatException,
            reason: 'Expected "$invalid" to be rejected',
          );
          expect(IsoDate.tryParseDate(invalid), isNull);
        }
      },
    );

    test('parses timestamps to local time and extracts local day bounds', () {
      final parsed = IsoDate.parseTimestamp('2026-12-04T08:05:09.123');
      expect(parsed.isUtc, isFalse);
      expect(parsed, DateTime(2026, 12, 4, 8, 5, 9, 123));

      expect(IsoDate.extractDatePart('2026-12-04T23:59:59.999'), '2026-12-04');

      final bounds = IsoDate.localDayBounds(DateTime(2026, 12, 4));
      expect(bounds.startInclusive, '2026-12-04T00:00:00.000');
      expect(bounds.endInclusive, '2026-12-04T23:59:59.999');

      final combined = IsoDate.combineLocalDateWithTime(
        DateTime(2026, 1, 15),
        DateTime(2026, 12, 4, 14, 22, 11, 90),
      );
      expect(combined, DateTime(2026, 1, 15, 14, 22, 11, 90));
    });
  });
}
