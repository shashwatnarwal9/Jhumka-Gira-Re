import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  late MemoryLocalStore local;
  late FakeRemoteRecords remote;
  late RecordTripRepository repo;

  Trip trip(String id, {DateTime? at}) =>
      Trip.start(id: id, at: at ?? t0, currentActive: null).valueOrNull!;

  setUp(() {
    local = MemoryLocalStore();
    remote = FakeRemoteRecords();
    repo = RecordTripRepository(local, remote: remote);
  });

  test('a saved trip is readable at once and synced with a create', () async {
    await repo.saveTrip(trip('a'));
    expect((await repo.activeTrip())?.id, 'a');
    expect((await repo.sync()).isOk, isTrue);
    expect(remote.creates, 1);
    expect(await repo.hasUnsyncedChanges(), isFalse);
  });

  test('a later change to a synced trip is sent as an update', () async {
    await repo.saveTrip(trip('a'));
    await repo.sync();
    await repo.saveTrip(trip('a').end(t0.add(const Duration(hours: 1))));
    await repo.sync();
    expect(remote.creates, 1);
    expect(remote.updates, 1);
    expect(remote.records.values.single['status'], 'ENDED');
  });

  test('offline: changes stay queued and go out once on reconnect', () async {
    remote.offline = true;
    await repo.saveTrip(trip('a'));
    final result = await repo.sync();
    expect(result.errorOrNull?.code, ErrorCode.networkOffline);
    expect(await repo.hasUnsyncedChanges(), isTrue);

    remote.offline = false;
    expect((await repo.sync()).isOk, isTrue);
    expect(await repo.sync(), isA<Ok<void>>());
    expect(remote.creates, 1, reason: 'no duplicate create');
  });

  test('concurrent syncs never create the same record twice', () async {
    await repo.saveTrip(trip('a'));
    await Future.wait([repo.sync(), repo.sync(), repo.sync()]);
    expect(remote.creates, 1);
  });

  test('a write made while a sync is running is not lost', () async {
    await repo.saveTrip(trip('a'));
    final syncing = repo.sync();
    await repo.saveTrip(trip('a').end(t0));
    await syncing;
    await repo.sync();
    expect(remote.records.values.single['status'], 'ENDED');
    expect(await repo.hasUnsyncedChanges(), isFalse);
  });

  test(
    'refresh pulls server trips but never overwrites a dirty local one',
    () async {
      remote.records[(RecordType.trip, 'srv')] = trip(
        'srv',
        at: t0.subtract(const Duration(days: 1)),
      ).end(t0).toJson();
      remote.records[(RecordType.trip, 'a')] = trip('a').toJson();
      remote.offline = true;
      await repo.saveTrip(trip('a').end(t0)); // local change, not yet synced
      remote.offline = false;

      // The push inside refresh sends the local ENDED version first.
      expect((await repo.refresh()).isOk, isTrue);
      final trips = await repo.trips();
      expect(trips.map((t) => t.id), ['a', 'srv']);
      expect(trips.first.status, TripStatus.ended);
    },
  );

  test('trips are listed newest first', () async {
    await repo.saveTrip(trip('old', at: t0).end(t0));
    await repo.saveTrip(trip('new', at: t0.add(const Duration(days: 1))));
    expect((await repo.trips()).map((t) => t.id), ['new', 'old']);
  });

  test('clearLocal empties the cache (FR-1.2)', () async {
    await repo.saveTrip(trip('a'));
    await repo.clearLocal();
    expect(await repo.trips(), isEmpty);
  });

  group('FR-2.5 deleteTrip', () {
    Future<void> seed(String id) async {
      await repo.saveTrip(trip(id).end(t0));
      await repo.saveItems([
        Item(
          id: '$id-i',
          tripId: id,
          name: 'keys',
          category: ItemCategory.keys,
        ),
      ]);
      await repo.saveCheck(
        Check.startFitcheck(
          id: '$id-c',
          tripId: id,
          itemIds: ['$id-i'],
          at: t0,
        ),
      );
    }

    bool onServer(String id) => remote.records.values.any(
      (j) => j['id'] == id || j['tripId'] == id,
    );

    test('removes the trip and its records on the server and here, and '
        'nothing of another trip', () async {
      await seed('a');
      await seed('b');
      await repo.sync();

      expect((await repo.deleteTrip('a')).isOk, isTrue);

      expect(onServer('a'), isFalse);
      expect(await repo.items('a'), isEmpty);
      expect(await repo.checks('a'), isEmpty);
      expect((await repo.trips()).map((t) => t.id), ['b']);
      expect(onServer('b'), isTrue);
      expect(await repo.hasUnsyncedChanges(), isFalse);
    });

    test('records the server never received are simply dropped', () async {
      remote.offline = true;
      await seed('a');
      remote.offline = false;
      remote.records.clear();

      expect((await repo.deleteTrip('a')).isOk, isTrue);
      expect(await repo.trips(), isEmpty);
      expect(
        await repo.hasUnsyncedChanges(),
        isFalse,
        reason: 'no resurrection',
      );
    });

    test('offline: nothing is deleted anywhere', () async {
      await seed('a');
      await repo.sync();
      remote.offline = true;

      final result = await repo.deleteTrip('a');

      expect(result.errorOrNull?.code, ErrorCode.networkOffline);
      expect(await repo.items('a'), isNotEmpty);
      expect((await repo.trips()).single.id, 'a');
    });
  });

  test('local-only mode (no remote) has nothing to sync', () async {
    final localOnly = RecordTripRepository(MemoryLocalStore());
    await localOnly.saveTrip(trip('a'));
    expect((await localOnly.sync()).isOk, isTrue);
    expect(await localOnly.hasUnsyncedChanges(), isFalse);
  });

  test(
    'items and checks are stored per trip, checks in evidence order',
    () async {
      const items = [
        Item(id: 'i1', tripId: 'a', name: 'keys', category: ItemCategory.keys),
        Item(id: 'i2', tripId: 'a', name: 'ring', category: ItemCategory.ring),
        Item(id: 'x', tripId: 'b', name: 'bag', category: ItemCategory.bag),
      ];
      await repo.saveItems(items);
      await repo.saveCheck(
        Check.startFitcheck(
          id: 'c2',
          tripId: 'a',
          itemIds: const ['i1'],
          at: t0.add(const Duration(hours: 1)),
        ),
      );
      await repo.saveCheck(
        Check.startFitcheck(
          id: 'c1',
          tripId: 'a',
          itemIds: const ['i1'],
          at: t0,
        ),
      );
      expect((await repo.items('a')).map((i) => i.id), ['i1', 'i2']);
      expect((await repo.checks('a')).map((c) => c.id), ['c1', 'c2']);
      await repo.sync();
      expect(
        remote.records.keys.where((k) => k.$1 == RecordType.item),
        hasLength(3),
      );
    },
  );
}
