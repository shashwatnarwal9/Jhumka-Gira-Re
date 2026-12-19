import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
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

  test(
    'TC-31 FR-2.3 endTrip stops tracking and stores the path distance',
    () async {
      final buffer = MemoryPositionBuffer();
      final source = FakeLocationSource();
      final c = testContainer(
        clock: FakeClock(t0),
        buffer: buffer,
        location: source,
      );
      final notifier = c.read(tripControllerProvider.notifier);
      await c.read(tripControllerProvider.future);
      final trip = (await notifier.startTrip()).valueOrNull!;
      await c.read(trackingControllerProvider.notifier).start(trip);
      for (var i = 0; i < 3; i++) {
        source.emit(walkFix(t0, i));
        await pumpEventQueue();
      }
      final ended = (await notifier.endTrip()).valueOrNull!;
      expect(ended.distanceM, closeTo(22.2, 0.5));
      expect(source.listening, isFalse);
      expect(c.read(trackingControllerProvider).tracking, isFalse);
    },
  );

  test(
    'TC-32 points left from a trip that ended offline are uploaded at startup',
    () async {
      final buffer = MemoryPositionBuffer();
      final store = FakePathStore();
      await buffer.append('old-trip', walkFix(t0, 0));
      final c = testContainer(
        clock: FakeClock(t0),
        buffer: buffer,
        pathStore: store,
      );
      await c.read(tripControllerProvider.future);
      await pumpEventQueue();
      expect(store.received, hasLength(1));
      expect(await buffer.pendingCount(), 0);
    },
  );

  group('FR-2.5 deleting a trip (BR-8)', () {
    late FakePathStore server;
    late FakePhotoStore photos;
    late FakeRemoteRecords remote;
    late FakeNotifier notes;
    late RecordTripRepository repo;
    late MemoryPositionBuffer buffer;
    late ProviderContainer c;
    TripController notifier() => c.read(tripControllerProvider.notifier);
    List<String> history() => [
      for (final t in c.read(tripControllerProvider).value!.history) t.id,
    ];
    bool onServer(String tripId) => remote.records.values.any(
      (j) => j['id'] == tripId || j['tripId'] == tripId,
    );

    setUp(() async {
      server = FakePathStore();
      photos = FakePhotoStore();
      remote = FakeRemoteRecords();
      notes = FakeNotifier();
      repo = RecordTripRepository(MemoryLocalStore(), remote: remote);
      buffer = MemoryPositionBuffer();
      c = testContainer(
        clock: FakeClock(t0),
        repository: repo,
        buffer: buffer,
        pathStore: server,
        photos: photos,
        notifier: notes,
      );
      addTearDown(c.dispose);
      await c.read(tripControllerProvider.future);
    });

    /// An ENDED trip with a fitcheck, one item photo, one item, a recorded
    /// point and its records on the server.
    Future<void> endedTrip(String id) async {
      await notifier().startTrip(
        id: id,
        fitcheckPhotoKey: 'fitchecks/me/$id/fitcheck.jpg',
        itemPhotoKeys: ['fitchecks/me/$id/item-0.jpg'],
        items: [
          Item(
            id: '$id-keys',
            tripId: id,
            name: 'keys',
            category: ItemCategory.keys,
          ),
        ],
      );
      await buffer.append(id, walkFix(t0, 0));
      await notifier().endTrip();
      await repo.sync();
    }

    test('TC-19 an ENDED trip goes with its server history, photos, records '
        'and local path; other trips stay', () async {
      await endedTrip('kept');
      await endedTrip('gone');
      // Its unanswered departure check still has a notification up.
      await repo.saveCheck(
        Check.departure(
          id: 'gone-stay',
          tripId: 'gone',
          lat: 28.6315,
          lng: 77.2167,
          arrivedAt: t0,
          departedAt: t0.add(const Duration(minutes: 15)),
          placeName: 'Cafe X',
        ),
      );
      expect(onServer('gone'), isTrue);

      final result = await notifier().deleteTrip('gone');

      expect(result.isOk, isTrue);
      expect(server.deletedTrips, ['gone']);
      expect(photos.deleted, [
        'fitchecks/me/gone/fitcheck.jpg',
        'fitchecks/me/gone/item-0.jpg',
      ]);
      expect(onServer('gone'), isFalse);
      expect(await repo.items('gone'), isEmpty);
      expect(await repo.checks('gone'), isEmpty);
      expect(await buffer.path('gone'), isEmpty);
      expect(notes.cancelled, ['gone-stay']);
      expect(history(), ['kept']);
      expect(onServer('kept'), isTrue);
      expect(await buffer.path('kept'), isNotEmpty);
    });

    test('an ACTIVE trip cannot be deleted and nothing is touched', () async {
      await notifier().startTrip(id: 'live');

      final result = await notifier().deleteTrip('live');

      expect(result.errorOrNull?.code, ErrorCode.illegalStateTransition);
      expect(server.deletedTrips, isEmpty);
      expect(photos.deleted, isEmpty);
      expect((await repo.trips()).single.id, 'live');
    });

    test('offline: the trip stays listed with its server copy, its unsent '
        'points never go up, and a retry later works', () async {
      server.offline = true;
      await endedTrip('gone'); // ended offline: its point is still unsent
      expect(await buffer.pendingCount(), 1);

      final result = await notifier().deleteTrip('gone');

      expect(result.errorOrNull?.code, ErrorCode.networkOffline);
      expect(photos.deleted, isEmpty);
      expect(onServer('gone'), isTrue);
      expect(history(), ['gone']);

      server.offline = false;
      await c.read(trackingControllerProvider.notifier).flush(force: true);
      expect(server.received, isEmpty);
      expect((await notifier().deleteTrip('gone')).isOk, isTrue);
      expect(history(), isEmpty);
    });

    test(
      'a photo that cannot be deleted keeps the records for a retry',
      () async {
        await endedTrip('gone');
        photos.failDelete = true;

        final result = await notifier().deleteTrip('gone');

        expect(result.errorOrNull?.code, ErrorCode.networkOffline);
        expect(await repo.items('gone'), isNotEmpty);
        expect(onServer('gone'), isTrue);
        expect(history(), ['gone']);
      },
    );
  });
}
