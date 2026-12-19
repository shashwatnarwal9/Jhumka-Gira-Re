import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:jhumka_gira_re/presentation/screens/checklist_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  late RecordTripRepository repo;
  late MemoryPositionBuffer buffer;

  setUp(() async {
    repo = RecordTripRepository(MemoryLocalStore());
    buffer = MemoryPositionBuffer();
    await repo.saveTrip(
      Trip.start(id: 'trip-1', at: t0, currentActive: null).valueOrNull!,
    );
    await repo.saveItems(const [
      Item(
        id: 'jhumka',
        tripId: 'trip-1',
        name: 'silver jhumka',
        category: ItemCategory.earrings,
      ),
    ]);
  });

  Future<void> seedDeparture({String id = 'c1', bool answered = false}) async {
    var check = Check.departure(
      id: id,
      tripId: 'trip-1',
      lat: 28.6315,
      lng: 77.2167,
      arrivedAt: t0.add(const Duration(minutes: 10)),
      departedAt: t0.add(const Duration(minutes: 24)),
      placeName: 'Cafe X',
    );
    if (answered) {
      check = check.answer(
        presentItemIds: const [],
        missingItemIds: const ['jhumka'],
        at: t0.add(const Duration(minutes: 25)),
        via: AnsweredVia.app,
      );
    }
    await repo.saveCheck(check);
  }

  Future<FakeLocationSource> pumpTripScreen(
    WidgetTester tester, {
    LocationAccess access = LocationAccess.granted,
    bool notificationsAllowed = true,
  }) async {
    final source = FakeLocationSource(access: access);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          ...fakeAppOverrides(
            clock: FakeClock(t0.add(const Duration(minutes: 30))),
            repository: repo,
            location: source,
            buffer: buffer,
            notifier: FakeNotifier(allowed: notificationsAllowed),
          ),
          tripMapBuilderProvider.overrideWithValue(
            (path, pins, _) => Text('map ${path.length} · pins ${pins.length}'),
          ),
        ],
        child: const MaterialApp(home: TripScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return source;
  }

  testWidgets('UC-06 tapping an item opens the items sheet with I lost this', (
    tester,
  ) async {
    await pumpTripScreen(tester);
    await tester.tap(find.text('silver jhumka'));
    await tester.pumpAndSettle();
    expect(find.text('With me'), findsOneWidget);
    expect(find.text('I lost this'), findsOneWidget);
    expect(find.text('Delete trip'), findsNothing, reason: 'trip is ACTIVE');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('NFR-6 shows the Tracking on pill, the map and Stop', (
    tester,
  ) async {
    await pumpTripScreen(tester);
    expect(find.text('Tracking on'), findsOneWidget);
    expect(find.text('map 0 · pins 0'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TC-02 denied: rationale instead of the map, tracking off', (
    tester,
  ) async {
    final source = await pumpTripScreen(
      tester,
      access: LocationAccess.denied,
    );
    expect(find.text('Location is needed for this trip'), findsOneWidget);
    expect(find.text('Tracking off'), findsOneWidget);
    expect(find.textContaining('map'), findsNothing);
    expect(find.text('Stop'), findsOneWidget, reason: 'Stop always visible');

    await tester.tap(find.text('Allow location'));
    await tester.pumpAndSettle();
    expect(source.requests, 1);
    expect(find.text('Tracking on'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('permanently denied offers Open settings', (tester) async {
    final source = await pumpTripScreen(
      tester,
      access: LocationAccess.permanentlyDenied,
    );
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(source.settingsOpened, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TC-25 notifications off: the pending check is shown in the '
      'app, answerable from the banner (FR-5.5)', (tester) async {
    await seedDeparture();
    await pumpTripScreen(tester, notificationsAllowed: false);

    expect(
      find.textContaining('departure checks appear here instead'),
      findsOneWidget,
    );
    expect(find.text('Still have everything?'), findsOneWidget);
    expect(find.textContaining('You left Cafe X'), findsOneWidget);

    await tester.tap(find.text('Answer'));
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('FR-5.7 the trip start and each stay are pins on the map', (
    tester,
  ) async {
    await buffer.append(
      'trip-1',
      PathPoint(lat: 28.63, lng: 77.21, t: t0, accuracy: 5),
    );
    await seedDeparture();
    await pumpTripScreen(tester);
    expect(find.text('map 1 · pins 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('FR-5.7 a stay shows its place, length and result', (
    tester,
  ) async {
    await seedDeparture(answered: true);
    await pumpTripScreen(tester);
    expect(find.text('Still have everything?'), findsNothing, reason: 'none');

    await tester.tap(find.text('Cafe X · 14 min'));
    await tester.pumpAndSettle();
    expect(find.text('Missing: silver jhumka'), findsOneWidget);
    expect(find.text('Change answer'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
