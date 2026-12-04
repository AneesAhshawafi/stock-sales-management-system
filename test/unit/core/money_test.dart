import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

void main() {
  group('Money', () {
    test('exposes YER constants and zero value', () {
      expect(Money.currencyCode, 'YER');
      expect(Money.currencySymbolAr, 'ر.ي');
      expect(Money.zero.minorAmount, 0);
      expect(Money.zero.isZero, isTrue);
      expect(Money.zero.isNonNegative, isTrue);
      expect(Money.zero.isPositive, isFalse);
      expect(Money.zero.isNegative, isFalse);
    });

    test('supports addition, subtraction, negation, abs, and comparisons', () {
      const a = Money(12500);
      const b = Money(2500);

      expect(a + b, const Money(15000));
      expect(a - b, const Money(10000));
      expect(b - a, const Money(-10000));
      expect(-a, const Money(-12500));
      expect(const Money(-12500).abs(), const Money(12500));

      expect(b < a, isTrue);
      expect(b <= a, isTrue);
      expect(b <= b, isTrue);
      expect(a > b, isTrue);
      expect(a >= b, isTrue);
      expect(a >= a, isTrue);
      expect(a.compareTo(b), greaterThan(0));
      expect(b.compareTo(a), lessThan(0));
      expect(a.compareTo(const Money(12500)), 0);
    });

    test(
      'preserves exact precision for large YER beyond double 2^53 limit',
      () {
        // 2^53 + 1 = 9,007,199,254,740,993 cannot be represented accurately in IEEE-754 double.
        const aboveDoubleExact = Money(9007199254740993);
        final plusOne = aboveDoubleExact + const Money(1);
        expect(plusOne.minorAmount, 9007199254740994);
        expect(plusOne - aboveDoubleExact, const Money(1));

        // Large multi-billion YER sums stay exact.
        const bigA = Money(5000000000000);
        const bigB = Money(2500000000001);
        expect(bigA + bigB, const Money(7500000000001));
      },
    );

    test('guards against 64-bit signed integer overflow', () {
      const maxInt = Money(0x7FFFFFFFFFFFFFFF);
      const minInt = Money(-0x7FFFFFFFFFFFFFFF - 1);

      expect(() => maxInt + const Money(1), throwsRangeError);
      expect(() => minInt - const Money(1), throwsRangeError);
      expect(() => -minInt, throwsRangeError);
      expect(() => minInt.abs(), throwsRangeError);
      expect(() => maxInt.multiplyByInt(2), throwsRangeError);
      expect(
        () => maxInt.multiplyByScaledQuantity(ScaledQuantity.fromInt(2)),
        throwsRangeError,
      );
    });

    test(
      'multiplies cleanly with ScaledQuantity without intermediate overflow',
      () {
        // Exact fractional quantity
        expect(
          const Money(2500)
              .multiplyByScaledQuantity(ScaledQuantity.parseDecimal('1.250')),
          const Money(3125),
        );

        // Zero
        expect(
          const Money(999999).multiplyByScaledQuantity(ScaledQuantity.zero),
          Money.zero,
        );
        expect(
          Money.zero.multiplyByScaledQuantity(
            ScaledQuantity.parseDecimal('3.5'),
          ),
          Money.zero,
        );

        // Round half away from zero at scale 1000
        expect(
          const Money(1)
              .multiplyByScaledQuantity(ScaledQuantity.parseDecimal('0.499')),
          const Money(0),
        );
        expect(
          const Money(1)
              .multiplyByScaledQuantity(ScaledQuantity.parseDecimal('0.500')),
          const Money(1),
        );
        expect(
          const Money(100)
              .multiplyByScaledQuantity(ScaledQuantity.parseDecimal('1.254')),
          const Money(125),
        );
        expect(
          const Money(100)
              .multiplyByScaledQuantity(ScaledQuantity.parseDecimal('1.255')),
          const Money(126),
        );

        // Symmetric rounding for negative values
        expect(
          const Money(-100)
              .multiplyByScaledQuantity(ScaledQuantity.parseDecimal('1.255')),
          const Money(-126),
        );
        expect(
          const Money(100)
              .multiplyByScaledQuantity(ScaledQuantity.parseDecimal('-1.255')),
          const Money(-126),
        );

        // Large intermediate product (10^15 * 20,000 = 2 * 10^19 > max int64),
        // yet final divided result (2 * 10^16) fits comfortably in 64-bit int.
        const largeUnitPrice = Money(1000000000000000);
        final largeQty = ScaledQuantity.fromInt(20);
        expect(
          largeUnitPrice.multiplyByScaledQuantity(largeQty),
          const Money(20000000000000000),
        );
      },
    );

    test('parses integer YER strings and rejects decimal fractions', () {
      expect(Money.parse('12500'), const Money(12500));
      expect(Money.parse(' 12,500 '), const Money(12500));
      expect(Money.parse('١٢٬٥٠٠'), const Money(12500));
      expect(Money.parse('-500'), const Money(-500));
      expect(Money.parse('+500'), const Money(500));

      expect(() => Money.parse(''), throwsFormatException);
      expect(() => Money.parse('12.5'), throwsFormatException);
      expect(() => Money.parse('abc'), throwsFormatException);
      expect(
        () => Money.parse('99999999999999999999999'),
        throwsFormatException,
      );
      expect(Money.tryParse('12.5'), isNull);
      expect(Money.tryParse('12,500'), const Money(12500));
    });

    test('formats amounts with comma grouping and optional currency label', () {
      expect(Money.zero.formatNumber(), '0');
      expect(const Money(500).formatNumber(), '500');
      expect(const Money(12500).formatNumber(), '12,500');
      expect(const Money(1000000).formatNumber(), '1,000,000');
      expect(const Money(-12500).formatNumber(), '-12,500');
      expect(
        const Money(-0x7FFFFFFFFFFFFFFF - 1).formatNumber(),
        '-9,223,372,036,854,775,808',
      );

      expect(const Money(12500).format(), '12,500 ر.ي');
      expect(const Money(12500).toDisplayString(), '12,500 ر.ي');
      expect(const Money(12500).format(includeCurrency: false), '12,500');
      expect(
        const Money(12500).format(currencyLabel: Money.currencyCode),
        '12,500 YER',
      );
    });
  });
}
