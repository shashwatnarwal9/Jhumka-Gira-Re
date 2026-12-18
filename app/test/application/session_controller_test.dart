import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/session_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  test('TC-27 FR-1.2 sign-out clears locally cached trip data', () async {
    final remote = FakeRemoteRecords();
    final repo = RecordTripRepository(MemoryLocalStore(), remote: remote);
    final c = testContainer(clock: FakeClock(t0), repository: repo);
    await c.read(tripControllerProvider.future);
    await c.read(tripControllerProvider.notifier).startTrip();

    final result = await c.read(sessionControllerProvider).signOut();

    expect(result.isOk, isTrue);
    expect(await repo.trips(), isEmpty);
    expect(remote.records, hasLength(1), reason: 'synced before clearing');
  });

  test('sign-out refuses to drop unsynced changes unless confirmed', () async {
    final remote = FakeRemoteRecords()..offline = true;
    final repo = RecordTripRepository(MemoryLocalStore(), remote: remote);
    final c = testContainer(clock: FakeClock(t0), repository: repo);
    await c.read(tripControllerProvider.future);
    await c.read(tripControllerProvider.notifier).startTrip();
    final session = c.read(sessionControllerProvider);

    final refused = await session.signOut();
    expect(refused.errorOrNull?.code, ErrorCode.networkOffline);
    expect(await repo.trips(), hasLength(1));

    final forced = await session.signOut(discardUnsynced: true);
    expect(forced.isOk, isTrue);
    expect(await repo.trips(), isEmpty);
  });
}
