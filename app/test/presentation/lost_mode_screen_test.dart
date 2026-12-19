import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';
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
        idPrefix: 'case',
      ),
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
}
