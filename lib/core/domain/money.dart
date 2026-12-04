import 'scaled_quantity.dart';

/// Pure integer monetary value object in Yemeni Rials (`YER`).
///
/// Each unit of [minorAmount] equals `1 YER` (`1 minor = 1 YER`). No `double`
/// or `REAL` floating-point arithmetic is used anywhere in this class.
class Money implements Comparable<Money> {
  /// Creates a [Money] amount from an integer [minorAmount] (`1 minor = 1 YER`).
  const Money(this.minorAmount);

  /// Currency code (`YER`).
  static const String currencyCode = 'YER';

  /// Arabic currency label per visual identity guidelines (`ر.ي`).
  static const String currencySymbolAr = 'ر.ي';

  /// Zero Yemeni Rials (`0`).
  static const Money zero = Money(0);

  static const int _maxInt64 = 0x7FFFFFFFFFFFFFFF;
  static const int _minInt64 = -0x7FFFFFFFFFFFFFFF - 1;

  static final BigInt _bigMaxInt64 = BigInt.from(_maxInt64);
  static final BigInt _bigMinInt64 = BigInt.from(_minInt64);
  static final BigInt _bigScale = BigInt.from(ScaledQuantity.scale);
  static final BigInt _bigHalfScale = BigInt.from(ScaledQuantity.scale ~/ 2);

  /// Integer monetary amount in Yemeni Rials (`1 minor = 1 YER`).
  final int minorAmount;

  /// Parses an integer monetary string (ASCII or Arabic-Indic digits, optional
  /// leading sign, and optional `,` or Arabic `٬` thousands separators).
  ///
  /// Rejects decimal separators because `1 minor = 1 YER` has no fractional
  /// minor units. Throws [FormatException] on invalid input or 64-bit overflow.
  static Money parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Money string cannot be empty.');
    }

    var index = 0;
    var isNegative = false;
    final first = trimmed.codeUnitAt(0);
    if (first == 0x2D /* - */ ) {
      isNegative = true;
      index = 1;
    } else if (first == 0x2B /* + */ ) {
      index = 1;
    }

    if (index >= trimmed.length) {
      throw FormatException('Invalid money string: "$input".');
    }

    final digits = StringBuffer();
    for (; index < trimmed.length; index++) {
      final code = trimmed.codeUnitAt(index);
      if (code == 0x2C /* , */ || code == 0x066C /* Arabic thousands ٬ */ ) {
        continue;
      }
      final digit = _normalizeDigit(code);
      if (digit == null) {
        throw FormatException('Invalid character in money string: "$input".');
      }
      digits.write(digit);
    }

    if (digits.isEmpty) {
      throw FormatException('No digits found in money string: "$input".');
    }

    var parsed = BigInt.parse(digits.toString());
    if (isNegative) {
      parsed = -parsed;
    }
    if (parsed > _bigMaxInt64 || parsed < _bigMinInt64) {
      throw FormatException('Money "$input" overflows 64-bit integer range.');
    }
    return Money(parsed.toInt());
  }

  /// Attempts to parse [input] with [parse], returning `null` if invalid.
  static Money? tryParse(String input) {
    try {
      return parse(input);
    } on FormatException {
      return null;
    }
  }

  static String? _normalizeDigit(int codeUnit) {
    if (codeUnit >= 0x30 && codeUnit <= 0x39) {
      return String.fromCharCode(codeUnit);
    }
    if (codeUnit >= 0x0660 && codeUnit <= 0x0669) {
      return String.fromCharCode(0x30 + (codeUnit - 0x0660));
    }
    if (codeUnit >= 0x06F0 && codeUnit <= 0x06F9) {
      return String.fromCharCode(0x30 + (codeUnit - 0x06F0));
    }
    return null;
  }

  bool get isZero => minorAmount == 0;
  bool get isPositive => minorAmount > 0;
  bool get isNegative => minorAmount < 0;
  bool get isNonNegative => minorAmount >= 0;

  Money operator +(Money other) {
    if ((other.minorAmount > 0 &&
            minorAmount > _maxInt64 - other.minorAmount) ||
        (other.minorAmount < 0 &&
            minorAmount < _minInt64 - other.minorAmount)) {
      throw RangeError(
        'Money addition overflow: $minorAmount + ${other.minorAmount}',
      );
    }
    return Money(minorAmount + other.minorAmount);
  }

  Money operator -(Money other) {
    if ((other.minorAmount < 0 &&
            minorAmount > _maxInt64 + other.minorAmount) ||
        (other.minorAmount > 0 &&
            minorAmount < _minInt64 + other.minorAmount)) {
      throw RangeError(
        'Money subtraction overflow: $minorAmount - ${other.minorAmount}',
      );
    }
    return Money(minorAmount - other.minorAmount);
  }

  Money operator -() {
    if (minorAmount == _minInt64) {
      throw RangeError('Money negation overflow for minimum int64.');
    }
    return Money(-minorAmount);
  }

  Money abs() {
    if (minorAmount == _minInt64) {
      throw RangeError('Money abs overflow for minimum int64.');
    }
    return Money(minorAmount.abs());
  }

  /// Multiplies this monetary amount by an integer [factor] using exact integer
  /// arithmetic, throwing [RangeError] if the result overflows signed 64-bit.
  Money multiplyByInt(int factor) {
    final result = BigInt.from(minorAmount) * BigInt.from(factor);
    if (result > _bigMaxInt64 || result < _bigMinInt64) {
      throw RangeError('Money multiplication overflow: $minorAmount * $factor');
    }
    return Money(result.toInt());
  }

  /// Multiplies this unit price by [qty] (`ScaledQuantity` scaled by `1000`)
  /// using exact integer arithmetic with **round half away from zero**.
  ///
  /// For non-negative values, this equals:
  /// `(minorAmount * qty.scaledValue + 500) ~/ 1000`
  /// computed with arbitrary-precision [BigInt] intermediates so large YER
  /// products never overflow intermediate 64-bit integers before dividing by
  /// `1000`. Negative products round symmetrically away from zero:
  /// `-( (abs(minorAmount * qty.scaledValue) + 500) ~/ 1000 )`.
  ///
  /// Throws [RangeError] only if the final rounded result exceeds signed
  /// 64-bit integer bounds.
  Money multiplyByScaledQuantity(ScaledQuantity qty) {
    final product = BigInt.from(minorAmount) * BigInt.from(qty.scaledValue);
    if (product == BigInt.zero) {
      return Money.zero;
    }

    final roundedAbs = (product.abs() + _bigHalfScale) ~/ _bigScale;
    final signedResult = product.isNegative ? -roundedAbs : roundedAbs;

    if (signedResult > _bigMaxInt64 || signedResult < _bigMinInt64) {
      throw RangeError(
        'Money multiplication result overflows 64-bit integer: '
        '$minorAmount * ${qty.toDisplayString()}',
      );
    }
    return Money(signedResult.toInt());
  }

  bool operator <(Money other) => minorAmount < other.minorAmount;
  bool operator <=(Money other) => minorAmount <= other.minorAmount;
  bool operator >(Money other) => minorAmount > other.minorAmount;
  bool operator >=(Money other) => minorAmount >= other.minorAmount;

  @override
  int compareTo(Money other) => minorAmount.compareTo(other.minorAmount);

  /// Formats the numeric value with thousands commas (e.g. `12,500`).
  String formatNumber() {
    final isNeg = minorAmount < 0;
    final digits = isNeg
        ? minorAmount.toString().substring(1)
        : minorAmount.toString();

    if (digits.length <= 3) {
      return isNeg ? '-$digits' : digits;
    }

    final buffer = StringBuffer();
    if (isNeg) {
      buffer.write('-');
    }
    final firstGroupLen = digits.length % 3;
    var index = 0;
    if (firstGroupLen > 0) {
      buffer.write(digits.substring(0, firstGroupLen));
      index = firstGroupLen;
    }
    while (index < digits.length) {
      if (index > 0) {
        buffer.write(',');
      }
      buffer.write(digits.substring(index, index + 3));
      index += 3;
    }
    return buffer.toString();
  }

  /// Formats this amount with thousands commas and optional currency label
  /// (defaults to `'12,500 ر.ي'`).
  String format({
    bool includeCurrency = true,
    String currencyLabel = currencySymbolAr,
  }) {
    final formatted = formatNumber();
    if (!includeCurrency) {
      return formatted;
    }
    return '$formatted $currencyLabel';
  }

  /// Convenience alias for [format] with the default Arabic currency label.
  String toDisplayString() => format();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Money && other.minorAmount == minorAmount;

  @override
  int get hashCode => minorAmount.hashCode;

  @override
  String toString() => 'Money($minorAmount YER)';
}
