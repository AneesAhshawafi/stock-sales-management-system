/// Pure-Dart helpers for consistent local ISO 8601 dates and timestamps.
///
/// Policy (`docs/database_analysis.md` §5.11):
/// - All occurrence timestamps are stored as local wall-clock ISO 8601 strings
///   in fixed `YYYY-MM-DDTHH:mm:ss.SSS` format (23 characters) so SQLite
///   lexicographical sorting and daily date-prefix matching match exact local
///   chronological order.
/// - Calendar dates are stored/queried as `YYYY-MM-DD`.
abstract final class IsoDate {
  static final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Formats [dateTime] as a local `YYYY-MM-DD` date string.
  static String formatDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${_pad4(local.year)}-${_pad2(local.month)}-${_pad2(local.day)}';
  }

  /// Formats [dateTime] as a compact local `YYYYMMDD` date string
  /// (used for `INV-YYYYMMDD-0001` daily invoice numbers).
  static String formatCompactDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${_pad4(local.year)}${_pad2(local.month)}${_pad2(local.day)}';
  }

  /// Formats [dateTime] as a fixed-width local ISO 8601 timestamp:
  /// `YYYY-MM-DDTHH:mm:ss.SSS`.
  static String formatTimestamp(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${_pad4(local.year)}-${_pad2(local.month)}-${_pad2(local.day)}'
        'T${_pad2(local.hour)}:${_pad2(local.minute)}:${_pad2(local.second)}'
        '.${_pad3(local.millisecond)}';
  }

  /// Formats [dateTime] as local `HH:mm` for report/UI display.
  static String formatTimeHm(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${_pad2(local.hour)}:${_pad2(local.minute)}';
  }

  /// Parses a strict `YYYY-MM-DD` string into a local midnight [DateTime].
  ///
  /// Throws [FormatException] if the format or calendar date (e.g. Feb 30) is
  /// invalid.
  static DateTime parseDate(String isoDate) {
    final match = _datePattern.firstMatch(isoDate.trim());
    if (match == null) {
      throw FormatException(
        'Invalid ISO date (expected YYYY-MM-DD): "$isoDate"',
      );
    }

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);

    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw FormatException('Non-existent calendar date: "$isoDate"');
    }
    return parsed;
  }

  /// Attempts to parse a strict `YYYY-MM-DD` string, returning `null` on error.
  static DateTime? tryParseDate(String isoDate) {
    try {
      return parseDate(isoDate);
    } on FormatException {
      return null;
    }
  }

  /// Parses an ISO 8601 timestamp string and normalizes it to local time.
  static DateTime parseTimestamp(String isoTimestamp) {
    return DateTime.parse(isoTimestamp.trim()).toLocal();
  }

  /// Extracts the `YYYY-MM-DD` local date prefix from [isoTimestamp].
  static String extractDatePart(String isoTimestamp) {
    return formatDate(parseTimestamp(isoTimestamp));
  }

  /// Combines the calendar date from [date] with the local time-of-day from
  /// [timeSource] (preserving millisecond precision).
  static DateTime combineLocalDateWithTime(DateTime date, DateTime timeSource) {
    final localDate = date.toLocal();
    final localTime = timeSource.toLocal();
    return DateTime(
      localDate.year,
      localDate.month,
      localDate.day,
      localTime.hour,
      localTime.minute,
      localTime.second,
      localTime.millisecond,
    );
  }

  /// Returns inclusive local day timestamp bounds `[startInclusive, endInclusive]`
  /// for SQLite range queries on `YYYY-MM-DDTHH:mm:ss.SSS` columns.
  static ({String startInclusive, String endInclusive}) localDayBounds(
    DateTime date,
  ) {
    final dayPrefix = formatDate(date);
    return (
      startInclusive: '${dayPrefix}T00:00:00.000',
      endInclusive: '${dayPrefix}T23:59:59.999',
    );
  }

  static String _pad2(int value) => value.toString().padLeft(2, '0');
  static String _pad3(int value) => value.toString().padLeft(3, '0');
  static String _pad4(int value) => value.toString().padLeft(4, '0');
}
