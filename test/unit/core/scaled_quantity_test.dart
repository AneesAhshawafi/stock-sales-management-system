import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

void main() {
  group('ScaledQuantity', () {
    test('constructs from integer scale without floating point', () {
      expect(ScaledQuantity.scale, 1000);
      expect(ScaledQuantity.zero.scaledValue, 0);
      expect(ScaledQuantity.one.scaledValue, 1000);
      expect(ScaledQuantity.fromInt(3).scaledValue, 3000);
      expect(ScaledQuantity.fromInt(-5).scaledValue, -5000);

      expect(
        () => ScaledQuantity.fromInt(0x7FFFFFFFFFFFFFFF),
        throwsRangeError,
      );
    });

    test('parses exact decimal strings without float drift', () {
      expect(ScaledQuantity.parseDecimal('0'), ScaledQuantity.zero);
      expect(ScaledQuantity.parseDecimal('0.000'), ScaledQuantity.zero);
      expect(ScaledQuantity.parseDecimal('1'), const ScaledQuantity(1000));
      expect(ScaledQuantity.parseDecimal('1.2'), const ScaledQuantity(1200));
      expect(ScaledQuantity.parseDecimal('1.25'), const ScaledQuantity(1250));
      expect(ScaledQuantity.parseDecimal('1.250'), const ScaledQuantity(1250));
      expect(ScaledQuantity.parseDecimal('1.005'), const ScaledQuantity(1005));
      expect(ScaledQuantity.parseDecimal('.5'), const ScaledQuantity(500));
      expect(
        ScaledQuantity.parseDecimal('-1.250'),
        const ScaledQuantity(-1250),
      );
      expect(
        ScaledQuantity.parseDecimal(' +2.05 '),
        const ScaledQuantity(2050),
      );

      // Classic IEEE-754 float trap: 0.1 + 0.2 == 0.3 exactly
      final a = ScaledQuantity.parseDecimal('0.1');
      final b = ScaledQuantity.parseDecimal('0.2');
      final c = ScaledQuantity.parseDecimal('0.3');
      expect(a + b, c);
      expect((a + b).toDisplayString(), '0.3');

      // Arabic-Indic digits and decimal separator
      expect(ScaledQuantity.parseDecimal('١٫٢٥٠'), const ScaledQuantity(1250));
      expect(ScaledQuantity.parseDecimal('٠٫٥'), const ScaledQuantity(500));
    });

    test('rejects invalid decimal strings and > 3 decimal places', () {
      const invalidInputs = <String>[
        '',
        '   ',
        '-',
        '+',
        '.',
        '5.',
        '1.2.3',
        '1.2345',
        '1.2500',
        '1,250',
        '12a',
        '999999999999999999999',
      ];

      for (final input in invalidInputs) {
        expect(
          () => ScaledQuantity.parseDecimal(input),
          throwsFormatException,
          reason: 'Expected "$input" to throw FormatException',
        );
        expect(ScaledQuantity.tryParseDecimal(input), isNull);
      }
    });

    test('supports arithmetic, comparisons, and overflow guards', () {
      final q1 = ScaledQuantity.parseDecimal('2.750');
      final q2 = ScaledQuantity.parseDecimal('1.250');

      expect(q1 + q2, ScaledQuantity.fromInt(4));
      expect(q1 - q2, ScaledQuantity.parseDecimal('1.5'));
      expect(q2 - q1, ScaledQuantity.parseDecimal('-1.5'));
      expect(-q2, const ScaledQuantity(-1250));
      expect(const ScaledQuantity(-1250).abs(), const ScaledQuantity(1250));

      expect(q2 < q1, isTrue);
      expect(q2 <= q1, isTrue);
      expect(q1 > q2, isTrue);
      expect(q1 >= q2, isTrue);
      expect(q1.compareTo(q2), greaterThan(0));

      const maxScaled = ScaledQuantity(0x7FFFFFFFFFFFFFFF);
      const minScaled = ScaledQuantity(-0x7FFFFFFFFFFFFFFF - 1);
      expect(() => maxScaled + const ScaledQuantity(1), throwsRangeError);
      expect(() => minScaled - const ScaledQuantity(1), throwsRangeError);
      expect(() => -minScaled, throwsRangeError);
      expect(() => minScaled.abs(), throwsRangeError);
    });

    test(
      'formats clean display strings and round-trips through parseDecimal',
      () {
        final samples = <ScaledQuantity, String>{
          ScaledQuantity.zero: '0',
          const ScaledQuantity(3000): '3',
          const ScaledQuantity(1500): '1.5',
          const ScaledQuantity(1250): '1.25',
          const ScaledQuantity(1005): '1.005',
          const ScaledQuantity(1): '0.001',
          const ScaledQuantity(-500): '-0.5',
          const ScaledQuantity(-1250): '-1.25',
        };

        for (final entry in samples.entries) {
          final formatted = entry.key.toDisplayString();
          expect(formatted, entry.value);
          expect(ScaledQuantity.parseDecimal(formatted), entry.key);
        }

        expect(
          const ScaledQuantity(3000).toDisplayString(trimTrailingZeros: false),
          '3.000',
        );
        expect(
          const ScaledQuantity(1250).toDisplayString(trimTrailingZeros: false),
          '1.250',
        );
        expect(
          ScaledQuantity.zero.toDisplayString(trimTrailingZeros: false),
          '0.000',
        );
      },
    );
  });
}
