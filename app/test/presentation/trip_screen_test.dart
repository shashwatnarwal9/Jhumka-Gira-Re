import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  Future<FakeLocationSource> pumpTripScreen(
    WidgetTester tester, {
    LocationAccess access = LocationAccess.granted,
    bool notificationsAllowed = true,
  }) async {
    final repo = RecordTripRepository(MemoryLocalStore());
    await repo.saveTrip(
      Trip.start(id: 'trip-1', at: t0, currentActive: null).valueOrNull!,
    );
    final source = FakeLocationSource(access: access);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          clockProvider.overrideWithValue(FakeClock(t0)),
          tripRepositoryProvider.overrideWithValue(repo),
          authGatewayProvider.overrideWithValue(const LocalOnlyAuthGateway()),
          locationSourceProvider.overrideWithValue(source),
          positionBufferProvider.overrideWithValue(MemoryPositionBuffer()),
          pathStoreProvider.overrideWithValue(FakePathStore()),
          notifierProvider.overrideWithValue(
            FakeNotifier(allowed: notificationsAllowed),
          ),
          tripMapBuilderProvider.overrideWithValue(
            (path) => Text('map ${path.length}'),
          ),
        ],
        child: const MaterialApp(home: TripScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return source;
  }

  testWidgets('NFR-6 shows the Tracking on pill, the map and Stop', (
    tester,
  ) async {
    await pumpTripScreen(tester);
    expect(find.text('Tracking on'), findsOneWidget);
    expect(find.text('map 0'), findsOneWidget);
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

  testWidgets('NFR-6 warns when notifications hide the tracking notice', (
    tester,
  ) async {
    await pumpTripScreen(tester, notificationsAllowed: false);
    expect(find.text('Tracking on'), findsOneWidget);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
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
}
