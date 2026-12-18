import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  test('starts with no active trip and empty history', () async {
    final c = testContainer(clock: FakeClock(t0));
    final state = await c.read(tripControllerProvider.future);
    expect(state.active, isNull);
    expect(state.history, isEmpty);
  });

  test(
    'TC-28 FR-2.1 startTrip creates an ACTIVE trip at the clock time',
    () async {
      final c = testContainer(clock: FakeClock(t0));
      await c.read(tripControllerProvider.future);
      final result = await c
          .read(tripControllerProvider.notifier)
          .startTrip(title: 'Bazaar');
      expect(result.valueOrNull?.startedAt, t0);
      final state = c.read(tripControllerProvider).value!;
      expect(state.active?.title, 'Bazaar');
      expect(state.active?.status, TripStatus.active);
    },
  );

  test(
    'TC-01 a second start returns TRIP_ALREADY_ACTIVE and keeps one trip',
    () async {
      final c = testContainer(clock: FakeClock(t0));
      final notifier = c.read(tripControllerProvider.notifier);
      await c.read(tripControllerProvider.future);
      await notifier.startTrip();
      final second = await notifier.startTrip();
      expect(second.errorOrNull?.code, ErrorCode.tripAlreadyActive);
      final state = c.read(tripControllerProvider).value!;
      expect(state.active?.id, 'trip-1');
      expect(state.history, isEmpty);
    },
  );

  test('FR-2.3 endTrip moves the trip to history as ENDED', () async {
    final clock = FakeClock(t0);
    final c = testContainer(clock: clock);
    final notifier = c.read(tripControllerProvider.notifier);
    await c.read(tripControllerProvider.future);
    await notifier.startTrip();
    clock.advance(const Duration(minutes: 45));
    final ended = await notifier.endTrip();
    expect(ended.valueOrNull?.endedAt, t0.add(const Duration(minutes: 45)));
    final state = c.read(tripControllerProvider).value!;
    expect(state.active, isNull);
    expect(state.history.single.status, TripStatus.ended);
  });

  test('endTrip without an active trip returns TRIP_NOT_ACTIVE', () async {
    final c = testContainer(clock: FakeClock(t0));
    await c.read(tripControllerProvider.future);
    final result = await c.read(tripControllerProvider.notifier).endTrip();
    expect(result.errorOrNull?.code, ErrorCode.tripNotActive);
  });

  test('a new trip can start after the previous one ended', () async {
    final c = testContainer(clock: FakeClock(t0));
    final notifier = c.read(tripControllerProvider.notifier);
    await c.read(tripControllerProvider.future);
    await notifier.startTrip();
    await notifier.endTrip();
    final again = await notifier.startTrip();
    expect(again.isOk, isTrue);
  });
}
