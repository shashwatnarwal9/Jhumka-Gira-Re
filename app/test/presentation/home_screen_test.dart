import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/presentation/app.dart';
import 'package:jhumka_gira_re/presentation/widgets/photo_picker.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';

void main() {
  Widget app({RecordTripRepository? repository, FakePathStore? server}) =>
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          ...fakeAppOverrides(
            clock: FakeClock(DateTime.utc(2026, 12, 18)),
            idPrefix: 'id',
            tagging: const FakeTaggingService(),
            repository: repository,
            pathStore: server,
          ),
          photoPickerProvider.overrideWithValue((_) async => '/p/photo.jpg'),
          tripMapBuilderProvider.overrideWithValue(
            (path, pins, _) => Text('map ${path.length}'),
          ),
          lostMapBuilderProvider.overrideWithValue(
            (path, segment, pins) => const SizedBox.expand(),
          ),
        ],
        child: const JhumkaApp(),
      );

  testWidgets('NFR-9 start a trip in three taps: Start, Tag, Start trip; then '
      'Stop puts it in history', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start trip')); // 1: camera opens itself
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tag my items')); // 2
    await tester.pumpAndSettle();
    expect(find.text('silver jhumka, left ear'), findsOneWidget);
    expect(find.text('Skipped (2)'), findsOneWidget);

    await tester.tap(find.text('Start trip')); // 3
    await tester.pumpAndSettle();
    expect(find.text('Tracking on'), findsOneWidget);
    expect(find.text('black sunglasses'), findsOneWidget, reason: 'strip');

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past')); // the filter: past trips only
    await tester.pumpAndSettle();
    expect(find.text('Past trips'), findsOneWidget);

    // UC-06 from a past trip: its items, "I lost this", Lost Mode.
    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I lost this').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find it'));
    await tester.pumpAndSettle();
    expect(find.textContaining('(trip end)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  /// An ENDED trip of 42 min and 1234 m with two stays.
  Future<RecordTripRepository> pastTrip() async {
    final repo = RecordTripRepository(MemoryLocalStore());
    final start = DateTime.utc(2026, 12, 17, 10);
    await repo.saveTrip(
      Trip(
        id: 'past',
        status: TripStatus.ended,
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 42)),
        distanceM: 1234,
      ),
    );
    await repo.saveCheck(
      Check.startFitcheck(
        id: 'f',
        tripId: 'past',
        itemIds: const [],
        at: start,
      ),
    );
    for (final minute in [10, 25]) {
      await repo.saveCheck(
        Check.departure(
          id: 'stay-$minute',
          tripId: 'past',
          lat: 28.63,
          lng: 77.21,
          arrivedAt: start.add(Duration(minutes: minute)),
          departedAt: start.add(Duration(minutes: minute + 10)),
        ),
      );
    }
    return repo;
  }

  Future<void> openPastTrip(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();
  }

  testWidgets('TC-39 FR-2.4 a past trip shows its time, length, distance and '
      'stays', (tester) async {
    await tester.pumpWidget(app(repository: await pastTrip()));
    await tester.pumpAndSettle();
    expect(find.textContaining(' · 42 min · 1.2 km · 2 stays'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'TC-40 FR-2.5 Delete trip asks first: Cancel keeps the trip, Delete '
    'removes it',
    (tester) async {
      final repo = await pastTrip();
      await tester.pumpWidget(app(repository: repo));
      await tester.pumpAndSettle();
      await openPastTrip(tester);

      await tester.tap(find.text('Delete trip'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this trip?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await repo.trips(), isNotEmpty);

      await tester.tap(find.text('Delete trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(await repo.trips(), isEmpty);
      expect(find.text('Trip deleted'), findsOneWidget);
      expect(find.byIcon(Icons.history), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'TC-40 FR-2.5 offline: the trip stays and the user is told to retry',
    (
      tester,
    ) async {
      final repo = await pastTrip();
      await tester.pumpWidget(
        app(repository: repo, server: FakePathStore()..offline = true),
      );
      await tester.pumpAndSettle();
      await openPastTrip(tester);
      await tester.tap(find.text('Delete trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          "Couldn't delete this trip. Check your connection and try "
          'again.',
        ),
        findsOneWidget,
      );
      expect(await repo.trips(), isNotEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('TC-40 a sheet swiped away during the deletion leaves the home '
      'screen in place', (tester) async {
    final repo = await pastTrip();
    final server = _GatedPathStore();
    await tester.pumpWidget(app(repository: repo, server: server));
    await tester.pumpAndSettle();
    await openPastTrip(tester);
    await tester.tap(find.text('Delete trip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20)); // the barrier above the sheet
    await tester.pumpAndSettle();
    expect(find.text('Delete trip'), findsNothing);

    server.gate.complete();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Jhumka Gira Re'), findsOneWidget);
    expect(find.text('Trip deleted'), findsOneWidget);
    expect(await repo.trips(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('M12 the header names the app in plain text, no ringed letters', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Jhumka Gira Re'), findsOneWidget);
    expect(find.text('Jhumk'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('M13 the header logo is the portrait, not the jhumka', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    bool asset(Widget w, String name) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName == name;
    expect(
      find.byWidgetPredicate((w) => asset(w, 'assets/images/logo.png')),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((w) => asset(w, 'assets/images/jhumka.png')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('FR-5.8 settings open from the home screen', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Departure check settings'));
    await tester.pumpAndSettle();
    expect(find.text('Ask after a stay of at least 10 min'), findsOneWidget);
    expect(find.text('Count as left once 75 m away'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('M10 search keeps matching past trips and hides the rest; '
      'clearing it shows them again', (tester) async {
    await tester.pumpWidget(app(repository: await pastTrip()));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.history), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nothing like it');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.history), findsNothing);

    await tester.enterText(find.byType(TextField), '42 MIN');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.history), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.history), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('M10 Lost Mode with no trip yet says so instead of opening', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lost Mode'));
    await tester.pumpAndSettle();
    expect(
      find.text('Lost Mode works on a trip. Start one first.'),
      findsOneWidget,
    );
    expect(find.text('I lost this'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("M10 Lost Mode opens the latest trip's items", (tester) async {
    await tester.pumpWidget(app(repository: await pastTrip()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lost Mode'));
    await tester.pumpAndSettle();
    expect(find.text('Delete trip'), findsOneWidget, reason: 'its sheet');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('M10 the Active filter hides past trips; Profile holds the '
      'settings, friends and sign out', (tester) async {
    await tester.pumpWidget(app(repository: await pastTrip()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.history), findsNothing);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Departure checks'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Lost Mode'), findsNothing);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Lost Mode'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TC-47 the Friends button shows how many requests wait', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final badge = tester.widget<Badge>(
      find.descendant(
        of: find.byTooltip('Friends'),
        matching: find.byType(Badge),
      ),
    );
    expect(badge.isLabelVisible, isTrue);
    expect((badge.label! as Text).data, '1');
  });
}

/// Holds the server deletion until [gate] completes.
class _GatedPathStore extends FakePathStore {
  final gate = Completer<void>();

  @override
  Future<Result<void>> deleteTripData(String tripId) async {
    await gate.future;
    return super.deleteTripData(tripId);
  }
}
