import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/algorithms/place_candidates.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';
import 'package:jhumka_gira_re/presentation/widgets/open_url.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_items_sheet.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';
import '../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  DateTime min(int m) => t0.add(Duration(minutes: m));
  String hm(int m) => DateFormat('h:mm a').format(min(m).toLocal());

  late RecordTripRepository repo;
  late MemoryPositionBuffer buffer;
  late FakePathStore server;
  late List<
    ({List<PathPoint> path, List<PathPoint> segment, List<MapPin> pins})
  >
  maps;
  late List<Uri> opened;
  PlaceSearch? places;

  Check departure(String id, int departedMin) => Check.departure(
    id: id,
    tripId: 't1',
    lat: origin.lat,
    lng: origin.lng,
    arrivedAt: min(departedMin - 15),
    departedAt: min(departedMin),
    placeName: id,
  );

  setUp(() async {
    repo = RecordTripRepository(MemoryLocalStore());
    buffer = MemoryPositionBuffer();
    server = FakePathStore();
    maps = [];
    opened = [];
    places = null;
    await repo.saveTrip(
      Trip.start(id: 't1', at: t0, currentActive: null).valueOrNull!,
    );
    await repo.saveItems(const [
      Item(
        id: 'jhumka',
        tripId: 't1',
        name: 'silver jhumka',
        category: ItemCategory.earrings,
      ),
      Item(id: 'keys', tripId: 't1', name: 'keys', category: ItemCategory.keys),
    ]);
    await repo.saveCheck(
      Check.startFitcheck(
        id: 'start',
        tripId: 't1',
        itemIds: const ['jhumka', 'keys'],
        at: t0,
      ),
    );
    final trace = Trace(t0)
      ..fix(0)
      ..walk(300)
      ..still(const Duration(minutes: 20))
      ..walk(300);
    for (final p in trace.fixes) {
      await buffer.append('t1', p);
    }
  });

  Widget app(Widget home) => ProviderScope(
    retry: (_, _) => null,
    overrides: [
      ...fakeAppOverrides(
        clock: FakeClock(min(60)),
        repository: repo,
        buffer: buffer,
        pathStore: server,
        places: places,
        idPrefix: 'case',
      ),
      openUrlProvider.overrideWithValue((uri) async {
        opened.add(uri);
        return true;
      }),
      lostMapBuilderProvider.overrideWithValue((path, segment, pins) {
        maps.add((path: path, segment: segment, pins: pins));
        return const SizedBox.expand();
      }),
    ],
    child: MaterialApp(home: home),
  );

  Future<void> pumpLostMode(WidgetTester tester) async {
    await tester.pumpWidget(
      app(const LostModeScreen(tripId: 't1', itemId: 'jhumka')),
    );
    await tester.pumpAndSettle();
  }

  Future<Item> jhumka() async =>
      (await repo.items('t1')).firstWhere((i) => i.id == 'jhumka');

  testWidgets('FR-6.2 the header names both checks and the map highlights '
      'the window segment', (tester) async {
    await repo.saveCheck(
      departure('Cafe X', 20).answer(
        presentItemIds: const ['jhumka', 'keys'],
        missingItemIds: const [],
        at: min(21),
        via: AnsweredVia.app,
      ),
    );
    await repo.saveCheck(
      departure('Shop Y', 50).answer(
        presentItemIds: const ['keys'],
        missingItemIds: const ['jhumka'],
        at: min(51),
        via: AnsweredVia.app,
      ),
    );
    await pumpLostMode(tester);
    expect(
      find.text(
        'Lost between ${hm(20)} (left Cafe X, all good) and ${hm(50)} '
        '(left Shop Y, missing)',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Last confirmed'), findsNothing);
    expect(find.byType(ItemThumbnail), findsOneWidget, reason: 'FR-4.6');
    final map = maps.last;
    expect(map.segment, isNotEmpty);
    expect(map.segment.length, lessThan(map.path.length));
    expect(
      map.pins.map((p) => p.kind),
      containsAll([PinKind.allGood, PinKind.missing]),
    );
    expect((await jhumka()).status, ItemStatus.lost);
  });

  testWidgets('UC-06 3a no missing mark: "since", with a last-confirmed note '
      'and the stop inside the window', (tester) async {
    await pumpLostMode(tester);
    expect(find.text('Lost since ${hm(0)} (trip start)'), findsOneWidget);
    expect(find.text('Last confirmed at the trip start.'), findsOneWidget);
    expect(find.textContaining('Stopped 20 min'), findsOneWidget);
    expect(maps.last.pins.map((p) => p.kind), contains(PinKind.stop));
  });

  testWidgets('UC-06 2b a pending check offers to narrow the window; '
      'answering it about the lost item recomputes', (tester) async {
    await repo.saveCheck(departure('Chai Corner', 30));
    await pumpLostMode(tester);
    expect(
      find.text('Answer the pending check to narrow this down'),
      findsOneWidget,
    );
    await tester.tap(find.text('Answer'));
    await tester.pumpAndSettle();
    // The checklist asks about the LOST item too, pre-marked with me.
    expect(find.text('silver jhumka'), findsOneWidget);
    await tester.tap(find.text('All good'));
    await tester.pumpAndSettle();

    expect(
      find.text('Lost since ${hm(30)} (left Chai Corner, all good)'),
      findsOneWidget,
    );
    expect(find.text('Answer'), findsNothing);
    expect((await jhumka()).status, ItemStatus.lost);
  });

  testWidgets('NO_PATH_IN_WINDOW: no local path and the server offline keeps '
      'the window times', (tester) async {
    await buffer.clear();
    server.offline = true;
    await pumpLostMode(tester);
    expect(
      find.text('No path was recorded in that time window.'),
      findsOneWidget,
    );
    expect(find.text('Lost since ${hm(0)} (trip start)'), findsOneWidget);
  });

  testWidgets('TC-18 Found it closes the case and sets the item FOUND', (
    tester,
  ) async {
    await pumpLostMode(tester);
    await tester.tap(find.text('Found it'));
    await tester.pumpAndSettle();
    expect(find.text('Marked found ${hm(60)}.'), findsOneWidget);
    expect(find.text('Not found'), findsNothing);
    expect((await jhumka()).status, ItemStatus.found);
    expect((await repo.lostCases('t1')).single.outcome, LostOutcome.found);
  });

  testWidgets('Not found closes the case and keeps the item LOST', (
    tester,
  ) async {
    await pumpLostMode(tester);
    await tester.tap(find.text('Not found'));
    await tester.pumpAndSettle();
    expect(find.text('Marked not found ${hm(60)}.'), findsOneWidget);
    expect((await jhumka()).status, ItemStatus.lost);
  });

  group('UC-06 "I lost this"', () {
    Future<void> openSheet(WidgetTester tester) async {
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => const TripItemsSheet(tripId: 't1'),
                ),
                child: const Text('items'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('items'));
      await tester.pumpAndSettle();
    }

    testWidgets('confirming opens Lost Mode for the item', (tester) async {
      await openSheet(tester);
      expect(find.text('I lost this'), findsNWidgets(2));
      await tester.tap(find.text('I lost this').first);
      await tester.pumpAndSettle();
      expect(find.text('Lost your silver jhumka?'), findsOneWidget);
      await tester.tap(find.text('Find it'));
      await tester.pumpAndSettle();
      expect(find.byType(LostModeScreen), findsOneWidget);
      expect((await jhumka()).status, ItemStatus.lost);
    });

    testWidgets('cancelling changes nothing', (tester) async {
      await openSheet(tester);
      await tester.tap(find.text('I lost this').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(LostModeScreen), findsNothing);
      expect((await jhumka()).status, ItemStatus.withMe);
      expect(await repo.lostCases('t1'), isEmpty);
    });
  });

  testWidgets('an item never confirmed present is refused with a message', (
    tester,
  ) async {
    await repo.saveItems(const [
      Item(
        id: 'later',
        tripId: 't1',
        name: 'ring',
        category: ItemCategory.ring,
      ),
    ]);
    await tester.pumpWidget(
      app(const LostModeScreen(tripId: 't1', itemId: 'later')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('This item was never confirmed with you on this trip.'),
      findsOneWidget,
    );
    expect(find.text('Found it'), findsNothing);
  });

  group('F7 places along the window', () {
    Place place(String title, double east, double north, {String? phone}) {
      final p = at(east, north);
      return Place(
        placeId: title,
        title: title,
        lat: p.lat,
        lng: p.lng,
        address: '$title, Connaught Place',
        phone: phone,
      );
    }

    final cafe = place('Cafe X', 300, 20, phone: '+91 11 2345 6789');
    final stall = place('Bangle Stand', 100, 30);

    testWidgets('FR-7.1 places show distance from the path and time nearby, '
        'in A4 order with the silent end of the trace as an unlisted stop', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      places = FakePlaceSearch([stall, cafe]);
      await pumpLostMode(tester);
      expect(
        find.textContaining(
          'Cafe X, Connaught Place\n20 m from your path · 22 min nearby\n'
          'Estimate: ',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('from your path · 2 min nearby'),
        findsOneWidget,
      );
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top(unlistedStopTitle), lessThan(top('Cafe X')));
      expect(top('Cafe X'), lessThan(top('Bangle Stand')));
    });

    testWidgets('FR-8.1 the top 5 rows show their estimate, the sixth does '
        'not', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      places = FakePlaceSearch([
        for (var x = 50.0; x < 600; x += 100) place('Shop $x', x, 10),
      ]);
      await pumpLostMode(tester);
      expect(find.byType(ListTile), findsAtLeastNWidgets(6));
      expect(
        find.textContaining(RegExp(r'Estimate: (\d+|<1) %')),
        findsNWidgets(5),
      );
    });

    testWidgets('TC-16 Call and WhatsApp only with a phone; they open tel: '
        'and wa.me with the item, place, date and window', (tester) async {
      places = FakePlaceSearch([stall, cafe]);
      await pumpLostMode(tester);
      expect(find.byTooltip('Call'), findsOneWidget);
      expect(find.byTooltip('WhatsApp'), findsOneWidget);

      await tester.tap(find.byTooltip('Call'));
      expect(opened.last, Uri.parse('tel:+911123456789'));

      await tester.tap(find.byTooltip('WhatsApp'));
      final wa = opened.last;
      expect(wa.host, 'wa.me');
      expect(wa.path, '/911123456789');
      final day = DateFormat('d MMM').format(t0.toLocal());
      expect(
        wa.queryParameters['text'],
        'Hello! I may have lost my silver jhumka at Cafe X on $day after '
        '${hm(0)}. Has anyone found it? Thank you.',
      );
    });

    testWidgets('UC-06 6a PLACES_UNAVAILABLE keeps the map and offers Retry', (
      tester,
    ) async {
      final flaky = _FlakyPlaces([cafe]);
      places = flaky;
      await pumpLostMode(tester);
      expect(
        find.text("Couldn't load nearby places. Try again."),
        findsOneWidget,
      );
      expect(maps, isNotEmpty, reason: 'the map stays');
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Cafe X'), findsOneWidget);
      expect(flaky.calls, 2);
    });

    testWidgets('a snapshot saved before A4 shows no estimates', (
      tester,
    ) async {
      places = FakePlaceSearch([stall, cafe]);
      await pumpLostMode(tester);
      final open = (await repo.lostCases('t1')).single;
      await repo.saveLostCase(
        open
            .withCandidates([
              for (final json in open.candidates) {...json}..remove('estimate'),
            ])
            .resolve(LostOutcome.notFound, min(61)),
      );
      await tester.pumpWidget(const SizedBox());
      await pumpLostMode(tester);
      expect(find.text('Cafe X'), findsOneWidget);
      expect(find.textContaining('Estimate: '), findsNothing);
    });

    test(
      'estimates read as whole percentages, "<1 %" when they round to 0',
      () {
        expect(
          [percent(0.4249), percent(0.005), percent(0.0049)],
          [
            '42 %',
            '1 %',
            '<1 %',
          ],
        );
      },
    );

    testWidgets('no listed places: the stops are still listed, without Call '
        'or WhatsApp', (tester) async {
      places = const FakePlaceSearch([]);
      await pumpLostMode(tester);
      expect(find.text(unlistedStopTitle), findsNWidgets(2));
      expect(find.byTooltip('Call'), findsNothing);
      expect(find.byTooltip('WhatsApp'), findsNothing);
    });

    testWidgets('no places and no stops nearby says so', (tester) async {
      // Missing at 4 min: the window is the first walk, with no stop in it.
      await repo.saveCheck(
        departure('Kiosk', 4).answer(
          presentItemIds: const ['keys'],
          missingItemIds: const ['jhumka'],
          at: min(5),
          via: AnsweredVia.app,
        ),
      );
      places = const FakePlaceSearch([]);
      await pumpLostMode(tester);
      expect(
        find.text('No places found near this part of your path.'),
        findsOneWidget,
      );
    });
  });
}

/// Fails the first call with PLACES_UNAVAILABLE, then returns [places].
class _FlakyPlaces implements PlaceSearch {
  _FlakyPlaces(this.places);

  final List<Place> places;
  int calls = 0;

  @override
  Future<Result<List<Place>>> findPlacesAlong({
    required String tripId,
    required List<({double lat, double lng})> samplePoints,
    int? radiusM,
  }) async => ++calls == 1 ? Err.of(ErrorCode.placesUnavailable) : Ok(places);
}
