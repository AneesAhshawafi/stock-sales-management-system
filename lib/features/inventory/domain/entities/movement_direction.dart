/// Explicit stock balance change sign (`stock_movements.direction`).
enum MovementDirection {
  inDirection('in', 'كمية داخلة'),
  outDirection('out', 'كمية خارجة');

  const MovementDirection(this.dbValue, this.arabicLabel);

  /// Canonical SQLite `TEXT` representation (`'in'` or `'out'`).
  final String dbValue;

  /// User-facing Arabic label paired with semantic badges.
  final String arabicLabel;

  /// Opposite direction used when generating compensating `'correction'` entries.
  MovementDirection get opposite => switch (this) {
    MovementDirection.inDirection => MovementDirection.outDirection,
    MovementDirection.outDirection => MovementDirection.inDirection,
  };

  /// Parses [value] from SQLite `stock_movements.direction`.
  static MovementDirection fromDbValue(String value) {
    final normalized = value.trim();
    for (final item in values) {
      if (item.dbValue == normalized) {
        return item;
      }
    }
    throw ArgumentError.value(
      value,
      'value',
      'Unsupported movement direction "$value".',
    );
  }
}
