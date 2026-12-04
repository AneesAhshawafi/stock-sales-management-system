/// Local operator entity stored in the `users` table (no passwords or roles).
class LocalUser {
  const LocalUser({
    required this.id,
    required this.displayName,
    required this.isActive,
  });

  /// Default seeded primary local user ID.
  static const int defaultPrimaryUserId = 1;

  /// Default seeded primary local user display name.
  static const String defaultPrimaryDisplayName = 'المستخدم الرئيسي';

  final int id;
  final String displayName;
  final bool isActive;

  LocalUser copyWith({int? id, String? displayName, bool? isActive}) {
    return LocalUser(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalUser &&
          other.id == id &&
          other.displayName == displayName &&
          other.isActive == isActive;

  @override
  int get hashCode => Object.hash(id, displayName, isActive);

  @override
  String toString() =>
      'LocalUser(id: $id, displayName: $displayName, isActive: $isActive)';
}
