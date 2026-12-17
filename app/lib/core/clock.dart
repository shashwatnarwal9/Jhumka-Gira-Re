/// Source of the current time. Inject it into anything time-based so tests
/// can use a fake clock. All times are UTC; convert only for display.
// ignore: one_member_abstracts, a port with one method is the point here.
abstract interface class Clock {
  DateTime now();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}
