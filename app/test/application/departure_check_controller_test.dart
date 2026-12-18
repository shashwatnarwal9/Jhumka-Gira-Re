import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/session_controller.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/data/settings_store.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/departure_settings.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/fakes.dart';
import '../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  late FakeLocationSource source;
  late FakeNotifier notifier;
  late RecordTripRepository repo;
  late MemoryPositionBuffer buffer;

  final cafe = Place(
    placeId: 'cafe',
    title: 'Cafe X',
    lat: at(205).lat,
    lng: at(205).lng,
    phone: '+91 00000 00001',
  );

  setUp(() {
    source = FakeLocationSource();
    notifier = FakeNotifier();
    repo = RecordTripRepository(MemoryLocalStore());
    buffer = MemoryPositionBuffer();
  });

  ProviderContainer container({
    PlaceSearch? places,
    DepartureSettings settings = const DepartureSettings(),
  }) => testContainer(
    clock: FakeClock(t0),
    repository: repo,
    location: source,
    buffer: buffer,
    notifier: notifier,
    places: places ?? FakePlaceSearch([cafe]),
    settings: MemorySettingsStore(settings),
  );

  /// Starts a trip with two items, attaches detection and starts tracking.
  Future<Trip> startTrip(ProviderContainer c) async {
    await c.read(tripControllerProvider.future);
    final trip =
        (await c
                .read(tripControllerProvider.notifier)
                .startTrip(
                  id: 'trip-a',
                  items: const [
                    Item(
                      id: 'jhumka',
                      tripId: 'trip-a',
                      name: 'silver jhumka',
                      category: ItemCategory.earrings,
                    ),
                    Item(
                      id: 'keys',
                      tripId: 'trip-a',
                      name: 'house keys',
                      category: ItemCategory.keys,
                    ),
                  ],
                ))
            .valueOrNull!;
    await c.read(departureCheckControllerProvider.notifier).attach(trip);
    await c.read(trackingControllerProvider.notifier).start(trip);
    return trip;
  }

  Future<void> feed(ProviderContainer c, List<PathPoint> fixes) async {
    for (final f in fixes) {
      source.emit(f);
      await pumpEventQueue();
    }
    await c.read(departureCheckControllerProvider.notifier).settled;
  }

  Trace cafeVisit() => Trace(t0)
    ..fix(0)
    ..walk(200)
    ..still(const Duration(minutes: 13))
    ..walk(300);

  test('FR-5.1/5.2 leaving a 13-min stay raises one named PENDING check and '
      'one notification', () async {
    final c = container();
    await startTrip(c);
    await feed(c, cafeVisit().fixes);

    final departures = c.read(departureCheckControllerProvider).departures;
    expect(departures, hasLength(1));
    final check = departures.single;
    expect(check.status, CheckStatus.pending);
    expect(check.placeName, 'Cafe X');
    expect(check.stayMinutes, inInclusiveRange(13, 14));
    expect(notifier.shown, hasLength(1));
    expect(notifier.shown.single.checkId, check.id);
    expect(
      notifier.shown.single.body,
      'You just left Cafe X after ${check.stayMinutes} min. '
      'Still have everything?',
    );
  });

  test('TC-17 BR-9 a 9-min stay raises nothing', () async {
    final c = container();
    await startTrip(c);
    await feed(
      c,
      (Trace(t0)
            ..fix(0)
            ..walk(200)
            ..still(const Duration(minutes: 8))
            ..walk(300))
          .fixes,
    );
    expect(c.read(departureCheckControllerProvider).departures, isEmpty);
    expect(notifier.shown, isEmpty);
  });

  test('TC-25 without notification permission the check is still created '
      'and listed as PENDING in the app', () async {
    notifier.allowed = false;
    final c = container();
    await startTrip(c);
    await feed(c, cafeVisit().fixes);

    expect(notifier.shown, isEmpty);
    final state = c.read(departureCheckControllerProvider);
    expect(state.pending, hasLength(1));
    expect(state.pending.single.placeName, 'Cafe X');
  });

  test(
    'offline: the stay is named by its length, the text says it once',
    () async {
      final c = container(places: const _OfflinePlaces());
      await startTrip(c);
      await feed(c, cafeVisit().fixes);

      final check = c.read(departureCheckControllerProvider).departures.single;
      expect(check.placeName, 'the place you stayed ${check.stayMinutes} min');
      expect(
        notifier.shown.single.body,
        'You just left the place you stayed ${check.stayMinutes} min. '
        'Still have everything?',
      );
    },
  );

  test('TC-24 "All good" recorded in the background is applied: ANSWERED, '
      'every item present, via the notification action', () async {
    final c = container();
    final trip = await startTrip(c);
    await feed(c, cafeVisit().fixes);
    final check = c.read(departureCheckControllerProvider).pending.single;

    final tappedAt = t0.add(const Duration(minutes: 20));
    notifier.tapAllGood(trip.id, check.id, tappedAt);
    await c.read(departureCheckControllerProvider.notifier).applyQuickAnswers();

    final answered = (await repo.checks(trip.id)).firstWhere(
      (x) => x.id == check.id,
    );
    expect(answered.status, CheckStatus.answered);
    expect(answered.answeredVia, AnsweredVia.notificationAction);
    expect(answered.answeredAt, tappedAt);
    expect(answered.presentItemIds.toSet(), {'jhumka', 'keys'});
    expect(answered.missingItemIds, isEmpty);
    expect(notifier.quickAnswers, isEmpty, reason: 'inbox drained');
    expect(c.read(departureCheckControllerProvider).pending, isEmpty);
  });

  test('TC-26 marking an item missing sets it MISSING and returns it for the '
      'Lost Mode offer', () async {
    final c = container();
    final trip = await startTrip(c);
    await feed(c, cafeVisit().fixes);
    final check = c.read(departureCheckControllerProvider).pending.single;

    final result = await c
        .read(departureCheckControllerProvider.notifier)
        .answer(
          tripId: trip.id,
          checkId: check.id,
          missingItemIds: {'jhumka'},
        );

    expect(result.valueOrNull?.map((i) => i.id), ['jhumka']);
    final items = {for (final i in await repo.items(trip.id)) i.id: i};
    expect(items['jhumka']!.status, ItemStatus.missing);
    expect(items['keys']!.status, ItemStatus.withMe);
    final answered = (await repo.checks(trip.id)).last;
    expect(answered.missingItemIds, ['jhumka']);
    expect(answered.presentItemIds, ['keys']);
    expect(answered.answeredVia, AnsweredVia.app);
    expect(notifier.cancelled, [check.id]);
  });

  test('answering again corrects the answer: MISSING back to WITH_ME, the '
      'older answer kept', () async {
    final c = container();
    final trip = await startTrip(c);
    await feed(c, cafeVisit().fixes);
    final check = c.read(departureCheckControllerProvider).pending.single;
    final departure = c.read(departureCheckControllerProvider.notifier);

    await departure.answer(
      tripId: trip.id,
      checkId: check.id,
      missingItemIds: {'jhumka'},
    );
    final again = await departure.answer(
      tripId: trip.id,
      checkId: check.id,
      missingItemIds: {},
    );

    expect(again.valueOrNull, isEmpty);
    final items = {for (final i in await repo.items(trip.id)) i.id: i};
    expect(items['jhumka']!.status, ItemStatus.withMe);
    final answered = (await repo.checks(trip.id)).last;
    expect(answered.missingItemIds, isEmpty);
    expect(answered.previousAnswers.single.missingItemIds, ['jhumka']);
  });

  test('"All good" keeps an item that is already MISSING missing', () async {
    final c = container();
    final trip = await startTrip(c);
    final departure = c.read(departureCheckControllerProvider.notifier);
    final visits = Trace(t0)
      ..fix(0)
      ..walk(200)
      ..still(const Duration(minutes: 13))
      ..walk(300);
    await feed(c, visits.fixes);
    final first = c.read(departureCheckControllerProvider).pending.single;
    await departure.answer(
      tripId: trip.id,
      checkId: first.id,
      missingItemIds: {'jhumka'},
    );
    final second = Trace(visits.t0)
      ..seconds = visits.seconds
      ..east = visits.east
      ..still(const Duration(minutes: 12))
      ..walk(300);
    await feed(c, second.fixes);
    final secondCheck = c.read(departureCheckControllerProvider).pending.single;

    notifier.tapAllGood(trip.id, secondCheck.id, t0);
    await departure.applyQuickAnswers();

    final answered = (await repo.checks(trip.id)).last;
    expect(answered.missingItemIds, ['jhumka']);
    expect(answered.presentItemIds, ['keys']);
  });

  test(
    'a quick answer for a check already answered in the app is ignored',
    () async {
      final c = container();
      final trip = await startTrip(c);
      await feed(c, cafeVisit().fixes);
      final check = c.read(departureCheckControllerProvider).pending.single;
      final departure = c.read(departureCheckControllerProvider.notifier);
      await departure.answer(
        tripId: trip.id,
        checkId: check.id,
        missingItemIds: {'keys'},
      );

      notifier.tapAllGood(trip.id, check.id, t0);
      await departure.applyQuickAnswers();

      final answered = (await repo.checks(trip.id)).last;
      expect(answered.missingItemIds, ['keys'], reason: 'app answer stands');
      expect(answered.previousAnswers, isEmpty);
      expect(notifier.quickAnswers, isEmpty);
    },
  );

  test('answering an unknown check is refused', () async {
    final c = container();
    final trip = await startTrip(c);
    final result = await c
        .read(departureCheckControllerProvider.notifier)
        .answer(tripId: trip.id, checkId: 'nope', missingItemIds: {});
    expect(result.errorOrNull?.code, ErrorCode.validationError);
  });

  test('after an app restart the stay is restored from the recorded path '
      'and no check is raised twice', () async {
    final c1 = container();
    final trip = await startTrip(c1);
    final visit = cafeVisit();
    final half = visit.fixes.length - 25; // still inside the stay
    await feed(c1, visit.fixes.sublist(0, half));
    expect(c1.read(departureCheckControllerProvider).departures, isEmpty);
    c1.dispose(); // the process dies mid-stay

    final c2 = container(); // same repository and recorded path
    await c2.read(tripControllerProvider.future);
    await c2.read(departureCheckControllerProvider.notifier).attach(trip);
    await c2.read(trackingControllerProvider.notifier).start(trip);
    await feed(c2, visit.fixes.sublist(half));
    expect(c2.read(departureCheckControllerProvider).departures, hasLength(1));

    final c3 = container(); // restart after the check exists
    await c3.read(tripControllerProvider.future);
    await c3.read(departureCheckControllerProvider.notifier).attach(trip);
    expect(c3.read(departureCheckControllerProvider).departures, hasLength(1));
  });

  test('FR-5.8 the dwell setting decides what counts as a stay', () async {
    final c = container(
      settings: const DepartureSettings(dwellMinutes: 3),
    );
    await startTrip(c);
    await feed(
      c,
      (Trace(t0)
            ..fix(0)
            ..walk(200)
            ..still(const Duration(minutes: 4))
            ..walk(300))
          .fixes,
    );
    expect(c.read(departureCheckControllerProvider).departures, hasLength(1));
  });

  test('ending the trip stops detection', () async {
    final c = container();
    await startTrip(c);
    await c.read(tripControllerProvider.notifier).endTrip();
    expect(c.read(departureCheckControllerProvider).tripId, isNull);
  });

  test(
    'after signing out and back in, a new trip still raises checks once',
    () async {
      final c = container();
      await startTrip(c);
      await c.read(tripControllerProvider.notifier).endTrip();
      final out = await c
          .read(sessionControllerProvider)
          .signOut(discardUnsynced: true);
      expect(out.isOk, isTrue);

      await c.read(tripControllerProvider.future);
      final trip =
          (await c
                  .read(tripControllerProvider.notifier)
                  .startTrip(
                    id: 'trip-b',
                    items: const [
                      Item(
                        id: 'ring',
                        tripId: 'trip-b',
                        name: 'gold ring',
                        category: ItemCategory.ring,
                      ),
                    ],
                  ))
              .valueOrNull!;
      await c.read(departureCheckControllerProvider.notifier).attach(trip);
      await c.read(trackingControllerProvider.notifier).start(trip);
      await feed(c, cafeVisit().fixes);
      expect(c.read(departureCheckControllerProvider).departures, hasLength(1));
      expect(
        (await repo.checks('trip-b')).where(
          (x) => x.type == CheckType.departure,
        ),
        hasLength(1),
      );
    },
  );

  test(
    'a failed restore does not wedge detection; attaching again works',
    () async {
      final failing = _FailingPathBuffer();
      final c = testContainer(
        clock: FakeClock(t0),
        repository: repo,
        location: source,
        buffer: failing,
        notifier: notifier,
        places: FakePlaceSearch([cafe]),
        settings: MemorySettingsStore(const DepartureSettings()),
      );
      await c.read(tripControllerProvider.future);
      final trip =
          (await c
                  .read(tripControllerProvider.notifier)
                  .startTrip(id: 'trip-a'))
              .valueOrNull!;
      final departure = c.read(departureCheckControllerProvider.notifier);
      await departure.attach(trip); // must not throw
      expect(c.read(departureCheckControllerProvider).tripId, isNull);

      failing.fail = false;
      await departure.attach(trip);
      await c.read(trackingControllerProvider.notifier).start(trip);
      await feed(c, cafeVisit().fixes);
      expect(c.read(departureCheckControllerProvider).departures, hasLength(1));
    },
  );

  test(
    'FR-5.2 a hanging place search does not hold the notification back',
    () async {
      DepartureCheckController.namingTimeout = const Duration(milliseconds: 50);
      addTearDown(
        () =>
            DepartureCheckController.namingTimeout = const Duration(seconds: 8),
      );
      final c = container(places: const _HangingPlaces());
      await startTrip(c);
      await feed(c, cafeVisit().fixes);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await c.read(departureCheckControllerProvider.notifier).settled;

      final check = c.read(departureCheckControllerProvider).departures.single;
      expect(check.placeName, startsWith('the place you stayed'));
      expect(notifier.shown, hasLength(1));
    },
  );

  test('the start fitcheck cannot be answered from a checklist', () async {
    final c = container();
    final trip = await startTrip(c);
    final start = (await repo.checks(trip.id)).first;
    expect(start.type, CheckType.startFitcheck);
    final result = await c
        .read(departureCheckControllerProvider.notifier)
        .answer(tripId: trip.id, checkId: start.id, missingItemIds: {'keys'});
    expect(result.errorOrNull?.code, ErrorCode.illegalStateTransition);
  });
}

class _OfflinePlaces implements PlaceSearch {
  const _OfflinePlaces();

  @override
  Future<Result<List<Place>>> findPlacesAlong({
    required String tripId,
    required List<GeoPoint> samplePoints,
    int? radiusM,
  }) async => Err.of(ErrorCode.networkOffline);
}

class _FailingPathBuffer extends MemoryPositionBuffer {
  bool fail = true;

  @override
  Future<List<PathPoint>> path(String tripId) async {
    if (fail) throw StateError('disk error');
    return super.path(tripId);
  }
}

class _HangingPlaces implements PlaceSearch {
  const _HangingPlaces();

  @override
  Future<Result<List<Place>>> findPlacesAlong({
    required String tripId,
    required List<GeoPoint> samplePoints,
    int? radiusM,
  }) => Completer<Result<List<Place>>>().future;
}
