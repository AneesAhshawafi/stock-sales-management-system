/// Pure integer fixed-scale quantity value object supporting 3 decimal places.
///
/// Internally stores `scaledValue = actualQuantity * 1000` so all arithmetic
/// remains exact integer math with zero floating-point (`double`/`REAL`) drift.
class ScaledQuantity implements Comparable<ScaledQuantity> {
  /// Creates a [ScaledQuantity] directly from its raw [scaledValue]
  /// (`actual * 1000`).
  const ScaledQuantity(this.scaledValue);

  /// Creates a [ScaledQuantity] from an integer quantity (e.g. `3` -> `3000`).
  ///
  /// Throws [RangeError] if `value * scale` overflows a signed 64-bit integer.
  factory ScaledQuantity.fromInt(int value) {
    if (value > _maxWhole || value < _minWhole) {
      throw RangeError(
        'Quantity $value overflows 64-bit scaled representation.',
      );
    }
    return ScaledQuantity(value * scale);
  }

  /// Scale factor corresponding to 3 decimal places (`1.000 == 1000`).
  static const int scale = 1000;

  /// Maximum number of fractional decimal digits supported.
  static const int decimalPlaces = 3;

  /// Zero quantity (`0`).
  static const ScaledQuantity zero = ScaledQuantity(0);

  /// Unit quantity (`1.000`).
  static const ScaledQuantity one = ScaledQuantity(scale);

  static const int _maxInt64 = 0x7FFFFFFFFFFFFFFF;
  static const int _minInt64 = -0x7FFFFFFFFFFFFFFF - 1;
  static const int _maxWhole = _maxInt64 ~/ scale;
  static const int _minWhole = _minInt64 ~/ scale;

  static final BigInt _bigMaxInt64 = BigInt.from(_maxInt64);
  static final BigInt _bigMinInt64 = BigInt.from(_minInt64);

  /// Raw scaled integer (`actual * 1000`).
  final int scaledValue;

  /// Parses an exact decimal string (up to 3 decimal places) without using
  /// `double.parse`.
  ///
  /// Accepts ASCII digits (`0-9`), Arabic-Indic digits (`٠-٩`), Eastern
  /// Arabic-Indic digits (`۰-۹`), optional leading `+` or `-`, and `.` or
  /// Arabic decimal separator `٫`.
  ///
  /// Throws [FormatException] when [input] is empty, malformed, has more than
  /// 3 decimal places, or overflows 64-bit integer bounds.
  static ScaledQuantity parseDecimal(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Quantity string cannot be empty.');
    }

    var index = 0;
    var isNegative = false;
    final firstUnit = trimmed.codeUnitAt(0);
    if (firstUnit == 0x2D /* - */ ) {
      isNegative = true;
      index = 1;
    } else if (firstUnit == 0x2B /* + */ ) {
      index = 1;
    }

    if (index >= trimmed.length) {
      throw FormatException('Invalid quantity string: "$input".');
    }

    final wholeDigits = StringBuffer();
    final fracDigits = StringBuffer();
    var seenDecimal = false;

    for (; index < trimmed.length; index++) {
      final code = trimmed.codeUnitAt(index);
      if (code == 0x2E /* . */ || code == 0x066B /* Arabic decimal ٫ */ ) {
        if (seenDecimal) {
          throw FormatException(
            'Multiple decimal separators in quantity: "$input".',
          );
        }
        seenDecimal = true;
        continue;
      }

      final digitChar = _normalizeDigit(code);
      if (digitChar == null) {
        throw FormatException('Invalid character in quantity: "$input".');
      }

      if (seenDecimal) {
        if (fracDigits.length >= decimalPlaces) {
          throw FormatException(
            'Quantity supports at most $decimalPlaces decimal places: "$input".',
          );
        }
        fracDigits.write(digitChar);
      } else {
        wholeDigits.write(digitChar);
      }
    }

    if (seenDecimal && fracDigits.isEmpty) {
      throw FormatException(
        'Trailing decimal separator in quantity: "$input".',
      );
    }
    if (wholeDigits.isEmpty && fracDigits.isEmpty) {
      throw FormatException('No digits found in quantity: "$input".');
    }

    final wholeText = wholeDigits.isEmpty ? '0' : wholeDigits.toString();
    final fracText = fracDigits.toString().padRight(decimalPlaces, '0');

    final wholeBig = BigInt.parse(wholeText);
    final fracBig = BigInt.parse(fracText);
    var combined = wholeBig * BigInt.from(scale) + fracBig;
    if (isNegative) {
      combined = -combined;
    }

    if (combined > _bigMaxInt64 || combined < _bigMinInt64) {
      throw FormatException(
        'Quantity "$input" overflows 64-bit integer range.',
      );
    }

    return ScaledQuantity(combined.toInt());
  }

  /// Attempts to parse [input] with [parseDecimal], returning `null` if invalid.
  static ScaledQuantity? tryParseDecimal(String input) {
    try {
      return parseDecimal(input);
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

  bool get isZero => scaledValue == 0;
  bool get isPositive => scaledValue > 0;
  bool get isNegative => scaledValue < 0;
  bool get isNonNegative => scaledValue >= 0;

  ScaledQuantity operator +(ScaledQuantity other) {
    if ((other.scaledValue > 0 &&
            scaledValue > _maxInt64 - other.scaledValue) ||
        (other.scaledValue < 0 &&
            scaledValue < _minInt64 - other.scaledValue)) {
      throw RangeError(
        'ScaledQuantity addition overflow: $scaledValue + ${other.scaledValue}',
      );
    }
    return ScaledQuantity(scaledValue + other.scaledValue);
  }

  ScaledQuantity operator -(ScaledQuantity other) {
    if ((other.scaledValue < 0 &&
            scaledValue > _maxInt64 + other.scaledValue) ||
        (other.scaledValue > 0 &&
            scaledValue < _minInt64 + other.scaledValue)) {
      throw RangeError(
        'ScaledQuantity subtraction overflow: $scaledValue - ${other.scaledValue}',
      );
    }
    return ScaledQuantity(scaledValue - other.scaledValue);
  }

  ScaledQuantity operator -() {
    if (scaledValue == _minInt64) {
      throw RangeError('ScaledQuantity negation overflow for minimum int64.');
    }
    return ScaledQuantity(-scaledValue);
  }

  ScaledQuantity abs() {
    if (scaledValue == _minInt64) {
      throw RangeError('ScaledQuantity abs overflow for minimum int64.');
    }
    return ScaledQuantity(scaledValue.abs());
  }

  bool operator <(ScaledQuantity other) => scaledValue < other.scaledValue;
  bool operator <=(ScaledQuantity other) => scaledValue <= other.scaledValue;
  bool operator >(ScaledQuantity other) => scaledValue > other.scaledValue;
  bool operator >=(ScaledQuantity other) => scaledValue >= other.scaledValue;

  @override
  int compareTo(ScaledQuantity other) =>
      scaledValue.compareTo(other.scaledValue);

  /// Formats this quantity into a clean decimal string without floating point.
  ///
  /// When [trimTrailingZeros] is `true` (default), trailing decimal zeros and
  /// redundant decimal points are removed (e.g., `3000 -> "3"`, `1250 -> "1.25"`,
  /// `1005 -> "1.005"`). When `false`, all 3 fractional digits are always
  /// rendered (`3000 -> "3.000"`).
  String toDisplayString({bool trimTrailingZeros = true}) {
    if (scaledValue == 0) {
      return trimTrailingZeros ? '0' : '0.000';
    }

    final isNeg = scaledValue < 0;
    final rawDigits = isNeg
        ? scaledValue.toString().substring(1)
        : scaledValue.toString();

    final padded = rawDigits.padLeft(decimalPlaces + 1, '0');
    final splitIndex = padded.length - decimalPlaces;
    final wholePart = padded.substring(0, splitIndex);
    var fracPart = padded.substring(splitIndex);

    if (trimTrailingZeros) {
      var end = fracPart.length;
      while (end > 0 && fracPart.codeUnitAt(end - 1) == 0x30) {
        end--;
      }
      fracPart = fracPart.substring(0, end);
    }

    final sign = isNeg ? '-' : '';
    if (fracPart.isEmpty) {
      return '$sign$wholePart';
    }
    return '$sign$wholePart.$fracPart';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScaledQuantity && other.scaledValue == scaledValue;

  @override
  int get hashCode => scaledValue.hashCode;

  @override
  String toString() =>
      'ScaledQuantity(${toDisplayString(trimTrailingZeros: false)})';
}
