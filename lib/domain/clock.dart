/// Injectable source of "now" so tests can fix time.
class Clock {
  const Clock();

  DateTime now() => DateTime.now();
}

/// A clock that always returns [fixed]; for tests.
class FixedClock extends Clock {
  const FixedClock(this.fixed);

  final DateTime fixed;

  @override
  DateTime now() => fixed;
}
