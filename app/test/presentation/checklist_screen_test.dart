import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/presentation/app.dart';
import 'package:jhumka_gira_re/presentation/screens/checklist_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  late RecordTripRepository repo;
  late FakeNotifier notifier;

  setUp(() async {
    repo = RecordTripRepository(MemoryLocalStore());
    notifier = FakeNotifier();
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
      Item(
        id: 'keys',
        tripId: 'trip-1',
        name: 'house keys',
        category: ItemCategory.keys,
      ),
    ]);
    await repo.saveCheck(
      Check.startFitcheck(
        id: 'start',
        tripId: 'trip-1',
        itemIds: const ['jhumka', 'keys'],
        at: t0,
      ),
    );
    await repo.saveCheck(
      Check.departure(
        id: 'c1',
        tripId: 'trip-1',
        lat: 28.6315,
        lng: 77.2167,
        arrivedAt: t0,
        departedAt: t0.add(const Duration(minutes: 14)),
        placeName: 'Shop Y',
      ),
    );
  });

  List<Override> overrides() => [
    ...fakeAppOverrides(
      clock: FakeClock(t0.add(const Duration(minutes: 15))),
      repository: repo,
      notifier: notifier,
    ),
    lostMapBuilderProvider.overrideWithValue(
      (path, segment, pins) => const SizedBox.shrink(),
    ),
  ];

  Future<void> pumpChecklist(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: overrides(),
        child: const MaterialApp(
          home: ChecklistScreen(tripId: 'trip-1', checkId: 'c1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('every item starts as with me; saving answers All good', (
    tester,
  ) async {
    await pumpChecklist(tester);
    expect(find.textContaining('You left Shop Y'), findsOneWidget);
    expect(find.text('With me'), findsNWidgets(2));

    await tester.tap(find.text('All good'));
    await tester.pumpAndSettle();
    final check = (await repo.checks('trip-1')).last;
    expect(check.status, CheckStatus.answered);
    expect(check.missingItemIds, isEmpty);
  });

  testWidgets('TC-26 marking an item missing sets it to MISSING and offers '
      'Lost Mode, which opens for it', (tester) async {
    await pumpChecklist(tester);
    await tester.tap(find.text('silver jhumka'));
    await tester.pumpAndSettle();
    expect(find.text('Missing'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final items = {for (final i in await repo.items('trip-1')) i.id: i};
    expect(items['jhumka']!.status, ItemStatus.missing);
    expect(find.text('silver jhumka is missing'), findsOneWidget);

    await tester.tap(find.text('Find it'));
    await tester.pumpAndSettle();
    expect(find.byType(LostModeScreen), findsOneWidget);
    expect(find.textContaining('(left Shop Y, missing)'), findsOneWidget);
  });

  testWidgets('M10 swiping a row left marks it Missing; swiping right marks '
      'it With me again', (tester) async {
    await pumpChecklist(tester);
    await tester.drag(find.text('silver jhumka'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    await tester.drag(find.text('silver jhumka'), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.text('Missing'), findsNothing);
    expect(find.text('All good'), findsOneWidget);
  });

  testWidgets('M10 a short swipe snaps back and changes nothing', (
    tester,
  ) async {
    await pumpChecklist(tester);
    await tester.timedDrag(
      find.text('house keys'),
      const Offset(-30, 0),
      const Duration(milliseconds: 500), // slow: no fling
    );
    await tester.pumpAndSettle();
    expect(find.text('With me'), findsNWidgets(2));
    expect(find.text('All good'), findsOneWidget);
  });

  testWidgets('"Not now" leaves the item missing and closes the checklist', (
    tester,
  ) async {
    await pumpChecklist(tester);
    await tester.tap(find.text('house keys'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.byType(LostModeScreen), findsNothing);
    final items = {for (final i in await repo.items('trip-1')) i.id: i};
    expect(items['keys']!.status, ItemStatus.missing);
  });

  testWidgets('FR-5.4 tapping a departure notification opens its checklist', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: overrides(),
        child: const JhumkaApp(),
      ),
    );
    await tester.pumpAndSettle();
    notifier.tapNotification('trip-1', 'c1');
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistScreen), findsOneWidget);
    expect(find.textContaining('You left Shop Y'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a notification that launched the app opens its checklist', (
    tester,
  ) async {
    notifier.launch = (tripId: 'trip-1', checkId: 'c1');
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: overrides(),
        child: const JhumkaApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
