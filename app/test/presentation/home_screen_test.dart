import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/presentation/app.dart';
import 'package:jhumka_gira_re/presentation/widgets/photo_picker.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';

void main() {
  Widget app() => ProviderScope(
    retry: (_, _) => null,
    overrides: [
      clockProvider.overrideWithValue(FakeClock(DateTime.utc(2026, 12, 18))),
      idGeneratorProvider.overrideWithValue(sequentialIds()),
      tripRepositoryProvider.overrideWithValue(
        RecordTripRepository(MemoryLocalStore()),
      ),
      authGatewayProvider.overrideWithValue(const LocalOnlyAuthGateway()),
      locationSourceProvider.overrideWithValue(FakeLocationSource()),
      positionBufferProvider.overrideWithValue(MemoryPositionBuffer()),
      pathStoreProvider.overrideWithValue(FakePathStore()),
      notifierProvider.overrideWithValue(FakeNotifier()),
      taggingServiceProvider.overrideWithValue(const FakeTaggingService()),
      photoStoreProvider.overrideWithValue(FakePhotoStore()),
      photoPickerProvider.overrideWithValue((_) async => '/p/photo.jpg'),
      tripMapBuilderProvider.overrideWithValue(
        (path) => Text('map ${path.length}'),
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
    await tester.pumpWidget(const SizedBox());
  });
}
