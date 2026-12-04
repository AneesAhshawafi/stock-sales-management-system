/// Pure-Dart time source abstraction so domain logic and tests remain
/// deterministic without calling `DateTime.now()` directly.
abstract interface class Clock {
  /// Returns the current local [DateTime].
  DateTime now();
}

/// Default [Clock] backed by the device's local system clock.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}
