import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/application/session_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';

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

  test(
    'sign-out forgets the friends list: the next account loads its own',
    () async {
      final social = FakeSocialService(clock: FakeClock(t0));
      final c = testContainer(clock: FakeClock(t0), social: social);
      await c.read(friendsControllerProvider.future);
      expect(social.calls.where((call) => call == 'overview'), hasLength(1));

      expect((await c.read(sessionControllerProvider).signOut()).isOk, isTrue);
      await c.read(friendsControllerProvider.future);

      expect(social.calls.where((call) => call == 'overview'), hasLength(2));
    },
  );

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

  test(
    'sign-out with unsent positions offline is refused, then clears them',
    () async {
      final buffer = MemoryPositionBuffer();
      final store = FakePathStore()..offline = true;
      final c = testContainer(
        clock: FakeClock(t0),
        buffer: buffer,
        pathStore: store,
      );
      await buffer.append(
        'trip-x',
        PathPoint(lat: 1, lng: 2, t: t0, accuracy: 5),
      );
      final session = c.read(sessionControllerProvider);
      expect(
        (await session.signOut()).errorOrNull?.code,
        ErrorCode.networkOffline,
      );
      expect(await buffer.pendingCount(), 1);
      expect((await session.signOut(discardUnsynced: true)).isOk, isTrue);
      expect(await buffer.path('trip-x'), isEmpty);
    },
  );
}
