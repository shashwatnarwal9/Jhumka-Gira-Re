import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/lost_mode_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';

import '../helpers/fakes.dart';
import '../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  DateTime min(int m) => t0.add(Duration(minutes: m));
  const args = (tripId: 't1', itemId: 'jhumka');

  late FakeClock clock;
  late RecordTripRepository repo;
  late MemoryPositionBuffer buffer;
  late FakePathStore server;

  Item item(String id) => Item(
    id: id,
    tripId: 't1',
    name: id,
    category: ItemCategory.earrings,
  );

  Check departure(String id, int departedMin) => Check.departure(
    id: id,
    tripId: 't1',
    lat: origin.lat,
    lng: origin.lng,
    arrivedAt: min(departedMin - 15),
    departedAt: min(departedMin),
    placeName: id,
  );

  Future<void> seed({List<Check> checks = const [], Trip? trip}) async {
    await repo.saveTrip(
      trip ?? Trip.start(id: 't1', at: t0, currentActive: null).valueOrNull!,
    );
    await repo.saveItems([item('jhumka'), item('keys')]);
    await repo.saveCheck(
      Check.startFitcheck(
        id: 'start',
        tripId: 't1',
        itemIds: const ['jhumka', 'keys'],
        at: t0,
      ),
    );
    for (final c in checks) {
      await repo.saveCheck(c);
    }
  }

  /// 30 min stop at 300 m (t 0:40–30:40), walk on, then a long gap.
  Future<void> recordPath() async {
    final trace = Trace(t0)
      ..fix(0)
      ..walk(300)
      ..still(const Duration(minutes: 30))
      ..walk(300);
    for (final p in trace.fixes) {
      await buffer.append('t1', p);
    }
  }

  setUp(() {
    clock = FakeClock(min(60));
    repo = RecordTripRepository(MemoryLocalStore());
    buffer = MemoryPositionBuffer();
    server = FakePathStore();
  });

  Future<LostModeState> open([LostModeArgs a = args]) async {
    final container = testContainer(
      clock: clock,
      repository: repo,
      buffer: buffer,
      pathStore: server,
    );
    addTearDown(container.dispose);
    final sub = container.listen(lostModeControllerProvider(a), (_, _) {});
    addTearDown(sub.close);
    return container.read(lostModeControllerProvider(a).future);
  }

  group('LostModeController (F6)', () {
    test('TC-10 opening computes the window, saves one open LostCase and '
        'marks the item LOST', () async {
      await seed(
        checks: [
          departure('Cafe X', 20).answer(
            presentItemIds: const ['jhumka', 'keys'],
            missingItemIds: const [],
            at: min(21),
            via: AnsweredVia.app,
          ),
          departure('Shop Y', 50).answer(
            presentItemIds: const ['keys'],
            missingItemIds: const ['jhumka'],
            at: min(51),
            via: AnsweredVia.app,
          ),
        ],
      );
      await recordPath();
      final state = await open();
      expect(state.window.start, min(20));
      expect(state.window.end, min(50));
      expect(state.window.lastPresent.placeName, 'Cafe X');
      expect(state.window.firstMissing?.placeName, 'Shop Y');
      final cases = await repo.lostCases('t1');
      expect(cases, hasLength(1));
      expect(cases.single.isOpen, isTrue);
      expect(cases.single.windowStart, min(20));
      expect(cases.single.firstMissingCheckId, 'Shop Y');
      final items = await repo.items('t1');
      expect(items.firstWhere((i) => i.id == 'jhumka').status, ItemStatus.lost);
      expect(items.firstWhere((i) => i.id == 'keys').status, ItemStatus.withMe);
    });

    test('reopening reuses the open case (exactly one open case)', () async {
      await seed();
      await open();
      clock.advance(const Duration(minutes: 5));
      await open();
      expect(await repo.lostCases('t1'), hasLength(1));
    });

    test('TC-11 no missing mark on an active trip: the window ends now and '
        'the stops inside it are listed', () async {
      await seed();
      await recordPath();
      final state = await open();
      expect(state.window.start, t0);
      expect(state.window.end, min(60));
      expect(state.window.endsNow, isTrue);
      // The 30 min stop, and the one still going on (no fixes since 38 min).
      expect(state.stops, hasLength(2));
      expect(state.stops.first.duration.inMinutes, inInclusiveRange(30, 31));
      expect(state.stops.last.departedAt, min(60));
      expect(state.noPath, isFalse);
      expect(state.segment, isNotEmpty);
    });

    test('TC-12 a PENDING check inside the window is not evidence but is '
        'offered; answering it narrows the window', () async {
      await seed(checks: [departure('Chai Corner', 30)]);
      final container = testContainer(
        clock: clock,
        repository: repo,
        buffer: buffer,
        pathStore: server,
      );
      addTearDown(container.dispose);
      final sub = container.listen(lostModeControllerProvider(args), (_, _) {});
      addTearDown(sub.close);
      var state = await container.read(lostModeControllerProvider(args).future);
      expect(state.window.start, t0, reason: 'PENDING is ignored');
      expect(state.window.pendingInside.single.id, 'Chai Corner');

      final answered = await container
          .read(departureCheckControllerProvider.notifier)
          .answer(
            tripId: 't1',
            checkId: 'Chai Corner',
            missingItemIds: const {},
            includeItemIds: const {'jhumka'},
          );
      expect(answered.isOk, isTrue);
      container.invalidate(lostModeControllerProvider(args));
      state = await container.read(lostModeControllerProvider(args).future);
      expect(state.window.start, min(30));
      expect(state.window.pendingInside, isEmpty);
      expect(
        (await repo.lostCases('t1')).single.lastPresentCheckId,
        'Chai Corner',
      );
      final jhumka = (await repo.items(
        't1',
      )).firstWhere((i) => i.id == 'jhumka');
      expect(jhumka.status, ItemStatus.lost, reason: 'answering keeps LOST');
    });

    test('no local path: the server path is used', () async {
      await seed();
      server.received.addAll(
        (Trace(t0)
              ..fix(0)
              ..walk(100))
            .fixes,
      );
      final state = await open();
      expect(state.path, hasLength(11));
      expect(state.noPath, isFalse);
    });

    test('no local path and the server offline: NO_PATH_IN_WINDOW, the '
        'window still shows', () async {
      await seed();
      server.offline = true;
      final state = await open();
      expect(state.noPath, isTrue);
      expect(state.window.start, t0);
    });

    test('an item that is not in the trip is refused', () async {
      await seed();
      await expectLater(
        open((tripId: 't1', itemId: 'nope')),
        throwsA(
          isA<AppError>().having(
            (e) => e.code,
            'code',
            ErrorCode.validationError,
          ),
        ),
      );
      expect(await repo.lostCases('t1'), isEmpty);
    });

    test('an item never confirmed present is refused', () async {
      await seed();
      await repo.saveItems([item('later')]);
      await expectLater(
        open((tripId: 't1', itemId: 'later')),
        throwsA(isA<AppError>()),
      );
      expect(await repo.lostCases('t1'), isEmpty);
    });

    test('TC-18 resolving FOUND closes the case and sets the item FOUND; '
        'a second resolve is refused', () async {
      await seed();
      final container = testContainer(
        clock: clock,
        repository: repo,
        buffer: buffer,
        pathStore: server,
      );
      addTearDown(container.dispose);
      final sub = container.listen(lostModeControllerProvider(args), (_, _) {});
      addTearDown(sub.close);
      await container.read(lostModeControllerProvider(args).future);
      final controller = container.read(
        lostModeControllerProvider(args).notifier,
      );
      expect((await controller.resolve(LostOutcome.found)).isOk, isTrue);
      final again = await controller.resolve(LostOutcome.notFound);
      expect(
        (again as Err<void>).error.code,
        ErrorCode.illegalStateTransition,
      );
      final saved = (await repo.lostCases('t1')).single;
      expect(saved.outcome, LostOutcome.found);
      expect(
        (await repo.items('t1')).firstWhere((i) => i.id == 'jhumka').status,
        ItemStatus.found,
      );
    });

    test(
      'resolving NOT_FOUND closes the case and keeps the item LOST',
      () async {
        await seed();
        final container = testContainer(
          clock: clock,
          repository: repo,
          buffer: buffer,
          pathStore: server,
        );
        addTearDown(container.dispose);
        final sub = container.listen(
          lostModeControllerProvider(args),
          (_, _) {},
        );
        addTearDown(sub.close);
        await container.read(lostModeControllerProvider(args).future);
        await container
            .read(lostModeControllerProvider(args).notifier)
            .resolve(LostOutcome.notFound);
        expect(
          (await repo.lostCases('t1')).single.outcome,
          LostOutcome.notFound,
        );
        expect(
          (await repo.items('t1')).firstWhere((i) => i.id == 'jhumka').status,
          ItemStatus.lost,
        );
        // Reopening shows the resolved case; no second case is opened.
        container.invalidate(lostModeControllerProvider(args));
        final state = await container.read(
          lostModeControllerProvider(args).future,
        );
        expect(state.lostCase.isOpen, isFalse);
        expect(await repo.lostCases('t1'), hasLength(1));
      },
    );
  });

  group('Lost Mode places (UC-06 step 6, UC-07)', () {
    Place place(String id, double east, double north) {
      final p = at(east, north);
      return Place(
        placeId: id,
        title: id,
        lat: p.lat,
        lng: p.lng,
        phone: '+91 11 2345 678${id.length}',
      );
    }

    late _CountingPlaces places;

    // The trace also ends with 22 silent minutes at 600 m, a stop with no
    // place near it, which A4 lists as 'stop'.
    List<String> ids(List<PlaceCandidate> cs) => [
      for (final c in cs) c.place.isUnlistedStop ? 'stop' : c.place.placeId,
    ];

    setUp(() async {
      places = _CountingPlaces([
        place('walked past', 100, 30),
        place('cafe', 300, 20),
        place('far away', 300, 400),
      ]);
      await seed(checks: [departure('Chai Corner', 30)]);
      await recordPath();
    });

    ProviderContainer container({bool appRetry = false}) {
      final c = appRetry
          // The app's container keeps Riverpod's default retry.
          ? ProviderContainer.test(
              overrides: fakeAppOverrides(
                clock: clock,
                repository: repo,
                buffer: buffer,
                pathStore: server,
                places: places,
              ),
            )
          : testContainer(
              clock: clock,
              repository: repo,
              buffer: buffer,
              pathStore: server,
              places: places,
            );
      addTearDown(c.dispose);
      c
        ..listen(lostModeControllerProvider(args), (_, _) {})
        ..listen(lostPlacesProvider(args), (_, _) {});
      return c;
    }

    test('places along the window are listed in A4 order and saved as '
        "the case's snapshot", () async {
      final c = container();
      final candidates = await c.read(lostPlacesProvider(args).future);
      expect(ids(candidates), ['stop', 'cafe', 'walked past']);
      expect(candidates[1].nearby.inMinutes, greaterThanOrEqualTo(30));
      expect(places.calls, 1);
      expect(places.lastSamples, isNotEmpty);
      expect(places.lastSamples.length, lessThanOrEqualTo(10));
      final snapshot = (await repo.lostCases('t1')).single.candidates;
      expect(snapshot.map((j) => j['placeId']), [
        for (final x in candidates) x.place.placeId,
      ]);
    });

    test('A4: stops with no listed place near them are candidates, the '
        'longest first', () async {
      places = _CountingPlaces([place('walked past', 100, 30)]);
      final c = container();
      final candidates = await c.read(lostPlacesProvider(args).future);
      expect(ids(candidates), ['stop', 'stop', 'walked past']);
      // The 30-min stay at 300 m, then the 22 silent minutes at 600 m.
      expect(candidates.first.place.lng, lessThan(candidates[1].place.lng));
      expect(candidates.first.place.telUri, isNull);
      expect(candidates.first.estimate, greaterThan(0.5));
    });

    test('UC-06 6a PLACES_UNAVAILABLE is shown, not retried on its own; '
        'Retry recovers', () async {
      places.failures = 1;
      final c = container(appRetry: true);
      await expectLater(
        c.read(lostPlacesProvider(args).future),
        throwsA(
          isA<AppError>().having(
            (e) => e.code,
            'code',
            ErrorCode.placesUnavailable,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(places.calls, 1, reason: 'no automatic retry');
      c.invalidate(lostPlacesProvider(args));
      final candidates = await c.read(lostPlacesProvider(args).future);
      expect(candidates, hasLength(3));
      expect(places.calls, 2);
    });

    test('resolving keeps the snapshot and does not search again', () async {
      final c = container();
      await c.read(lostPlacesProvider(args).future);
      await c
          .read(lostModeControllerProvider(args).notifier)
          .resolve(LostOutcome.found);
      await c.read(lostPlacesProvider(args).future);
      expect(places.calls, 1);
      final saved = (await repo.lostCases('t1')).single;
      expect(saved.outcome, LostOutcome.found);
      expect(saved.candidates, hasLength(3));
    });

    test('a resolved case shows its snapshot without searching', () async {
      final c = container();
      await c.read(lostPlacesProvider(args).future);
      await c
          .read(lostModeControllerProvider(args).notifier)
          .resolve(LostOutcome.notFound);
      c
        ..invalidate(lostModeControllerProvider(args))
        ..invalidate(lostPlacesProvider(args));
      final candidates = await c.read(lostPlacesProvider(args).future);
      expect(ids(candidates), ['stop', 'cafe', 'walked past']);
      expect(places.calls, 1);
    });

    test(
      'answering a pending check narrows the window and searches again',
      () async {
        final c = container();
        await c.read(lostPlacesProvider(args).future);
        await c
            .read(departureCheckControllerProvider.notifier)
            .answer(
              tripId: 't1',
              checkId: 'Chai Corner',
              missingItemIds: const {},
              includeItemIds: const {'jhumka'},
            );
        c.invalidate(lostModeControllerProvider(args));
        final narrowed = await c.read(
          lostModeControllerProvider(args).future,
        );
        expect(narrowed.window.start, min(30));
        final candidates = await c.read(lostPlacesProvider(args).future);
        expect(places.calls, 2);
        // After 30 min only the walk away from the 300 m stay and the end
        // at 600 m remain: 'walked past' is now 212 m away and dropped.
        expect(ids(candidates), ['stop', 'cafe']);
      },
    );
  });
}

/// Finds [places] within 80 m of any sample; fails [failures] times first.
class _CountingPlaces implements PlaceSearch {
  _CountingPlaces(this.places);

  final List<Place> places;
  int failures = 0;
  int calls = 0;
  List<GeoPoint> lastSamples = const [];

  @override
  Future<Result<List<Place>>> findPlacesAlong({
    required String tripId,
    required List<GeoPoint> samplePoints,
    int? radiusM,
  }) async {
    calls++;
    lastSamples = samplePoints;
    if (failures > 0) {
      failures--;
      return Err.of(ErrorCode.placesUnavailable);
    }
    return Ok([
      for (final p in places)
        if (samplePoints.any((s) => distanceM(s, p.geo) <= 80)) p,
    ]);
  }
}
