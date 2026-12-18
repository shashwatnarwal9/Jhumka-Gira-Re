import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/presentation/app.dart';
import 'package:jhumka_gira_re/presentation/widgets/photo_picker.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';

void main() {
  Widget app() => ProviderScope(
    retry: (_, _) => null,
    overrides: [
      ...fakeAppOverrides(
        clock: FakeClock(DateTime.utc(2026, 12, 18)),
        idPrefix: 'id',
        tagging: const FakeTaggingService(),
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

  testWidgets('FR-5.8 settings open from the home screen', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Departure check settings'));
    await tester.pumpAndSettle();
    expect(find.text('Ask after a stay of at least 10 min'), findsOneWidget);
    expect(find.text('Count as left once 75 m away'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
