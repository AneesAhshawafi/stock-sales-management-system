/// Normalization helpers for measurement unit display and duplicate detection.
abstract final class UnitNameNormalizer {
  static final RegExp _zeroWidthChars = RegExp(r'[\u200B-\u200F\uFEFF]');
  static final RegExp _arabicDiacriticsAndTatweel = RegExp(
    r'[\u0640\u064B-\u065F\u0670]',
  );
  static final RegExp _multiWhitespace = RegExp(r'\s+');

  /// Trims surrounding whitespace, removes invisible zero-width characters,
  /// and collapses internal whitespace runs into a single ASCII space.
  static String cleanDisplayName(String rawName) {
    return rawName
        .replaceAll(_zeroWidthChars, '')
        .trim()
        .replaceAll(_multiWhitespace, ' ');
  }

  /// Computes a canonical comparison key used to reject duplicate or
  /// confusing unit names (whitespace-collapsed, case-insensitive, and free
  /// of Arabic tatweel/diacritics and invisible formatting characters).
  static String comparisonKey(String rawName) {
    return rawName
        .replaceAll(_zeroWidthChars, '')
        .replaceAll(_arabicDiacriticsAndTatweel, '')
        .trim()
        .replaceAll(_multiWhitespace, ' ')
        .toLowerCase();
  }
}

/// Measurement unit entity (`units` table).
class UnitOfMeasure {
  const UnitOfMeasure({
    required this.id,
    required this.name,
    required this.isActive,
    required this.createdAt,
  });

  final int id;
  final String name;
  final bool isActive;
  final DateTime createdAt;

  UnitOfMeasure copyWith({
    int? id,
    String? name,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return UnitOfMeasure(
      id: id ?? this.id,
      name: name ?? this.name,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is UnitOfMeasure &&
            other.id == id &&
            other.name == name &&
            other.isActive == isActive &&
            other.createdAt == createdAt);
  }

  @override
  int get hashCode => Object.hash(id, name, isActive, createdAt);

  @override
  String toString() =>
      'UnitOfMeasure(id: $id, name: $name, isActive: $isActive, createdAt: $createdAt)';
}
