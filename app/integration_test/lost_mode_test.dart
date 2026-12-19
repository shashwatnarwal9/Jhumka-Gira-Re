// M5-M8 exit check on a device: a replayed trip; the Cafe X check is answered
// "All good" in the app, the Shop Y check with the jhumka missing; Lost Mode
// opens with the window between the two departures on the real map and the
// (demo) places along it, ranked by A4; a watcher presses a real Call button
// (adb tap). Then the trip ends, its history row is read and it is deleted
// (sqflite records and points, the photo files).
//
//   adb uninstall com.jhumkagirare.jhumka_gira_re   # fresh trip database
//   flutter test integration_test/lost_mode_test.dart -d <device> \
//     --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 \
//     --dart-define=DWELL_MINUTES=1
//
// Grant POST_NOTIFICATIONS on install (adb shell pm grant) so the permission
// dialog does not cover the app.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/bootstrap.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TC-38 M5 exit: checks answered in the app; Lost Mode shows the '
      'window between Cafe X and Shop Y', (tester) async {
    await bootstrap(overrides: devicePhotoOverrides);
    await openTripScreen(tester);
    await pumpUntilFound(tester, find.text('Tracking on'));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TripScreen)),
    );
    DepartureState departure() =>
        container.read(departureCheckControllerProvider);

    Future<void> waitForPending(String place) async {
      final deadline = DateTime.now().add(const Duration(minutes: 5));
      while (!departure().pending.any((c) => c.placeName == place)) {
        if (DateTime.now().isAfter(deadline)) {
          final tracking = container.read(trackingControllerProvider);
          final seen = [
            for (final c in departure().departures)
              '${c.placeName} ${c.status.name}',
          ];
          throw TestFailure(
            'No pending check at $place. Departures: $seen; tracking '
            '${tracking.tracking}, ${tracking.path.length} fixes, detecting '
            'trip ${departure().tripId}',
          );
        }
        await pumpFor(tester, const Duration(seconds: 2));
      }
      debugPrint('PENDING_CHECK $place');
      // The state can change between pumps: wait for the banner itself.
      await pumpUntilFound(tester, find.text('Answer'));
      // The banner slides up (M10); a tap mid-slide lands outside its parent.
      await pumpFor(tester, const Duration(seconds: 1));
    }

    await waitForPending('Cafe X');
    await tester.tap(find.text('Answer'));
    await pumpUntilFound(tester, find.text('All good'));
    await tester.tap(find.text('All good'));
    await pumpUntilFound(tester, find.text('Stop'));

    await waitForPending('Shop Y');
    await tester.tap(find.text('Answer'));
    // The trip screen's item chip has the same text while the route animates.
    final jhumkaRow = find.widgetWithText(
      ListTile,
      'silver jhumka, left ear',
    );
    await pumpUntilFound(tester, jhumkaRow);
    await pumpFor(tester, const Duration(seconds: 1));
    await tester.tap(jhumkaRow);
    await pumpUntilFound(tester, find.text('Save'));
    await tester.tap(find.text('Save'));
    await pumpUntilFound(tester, find.text('Find it'));
    // NFR-3: the window shows within 1 s (polling adds up to ~0.4 s here).
    final shown = Stopwatch()..start();
    await tester.tap(find.text('Find it'));
    await pumpUntilFound(tester, find.textContaining('(left Shop Y, missing)'));
    debugPrint('LOST_MODE_WINDOW_MS ${shown.elapsedMilliseconds}');
    expect(find.byType(LostModeScreen), findsOneWidget);
    // NFR-3 / FR-7.1: places along the window (demo places in fake mode).
    await pumpUntilFound(tester, find.byTooltip('Call'));
    debugPrint('PLACES_MS ${shown.elapsedMilliseconds}');
    expect(find.text('Shop Y'), findsOneWidget);
    expect(find.textContaining('(left Cafe X, all good)'), findsOneWidget);
    // FR-8.1: A4 ranks them; the top rows carry an estimate.
    expect(find.textContaining('Estimate: '), findsWidgets);

    final tripId = departure().tripId!;
    final repo = container.read(tripRepositoryProvider);
    final lostCase = (await repo.lostCases(tripId)).single;
    expect(lostCase.isOpen, isTrue);
    final jhumka = (await repo.items(
      tripId,
    )).firstWhere((i) => i.id == lostCase.itemId);
    expect(jhumka.status, ItemStatus.lost);
    for (final c in lostCase.candidates) {
      debugPrint(
        'CANDIDATE ${c['title']} ${c['distanceM']} m ${c['nearbyS']} s '
        '${c['estimate']}',
      );
    }
    debugPrint(
      'LOST_MODE_SHOWN ${lostCase.windowStart}..${lostCase.windowEnd}',
    );
    // Time for the map tiles and an external screenshot.
    await pumpFor(tester, const Duration(seconds: 20));

    // FR-7.2 on the device: the watcher taps the first Call button for real
    // (adb input tap) at these physical pixels, screenshots the dialer and
    // presses Back. Live tests drop device taps unless told otherwise.
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    final lifecycle = <AppLifecycleState>[];
    final listener = AppLifecycleListener(onStateChange: lifecycle.add);
    binding.shouldPropagateDevicePointerEvents = true;
    final call = tester.getCenter(find.byTooltip('Call').first);
    final dpr = tester.view.devicePixelRatio;
    debugPrint(
      'PLACES_SHOWN ${(call.dx * dpr).round()} ${(call.dy * dpr).round()}',
    );
    await pumpFor(tester, const Duration(seconds: 25));
    binding.shouldPropagateDevicePointerEvents = false;
    listener.dispose();
    debugPrint('CALL_LIFECYCLE $lifecycle');
    // The dialer covered the app (paused), then Back brought it back.
    expect(
      lifecycle,
      containsAllInOrder([AppLifecycleState.paused, AppLifecycleState.resumed]),
    );

    await tester.tap(find.text('Found it'));
    await pumpUntilFound(tester, find.textContaining('Marked found'));
    expect((await repo.lostCases(tripId)).single.outcome, LostOutcome.found);

    // M8 (FR-2.4, FR-2.5): end the trip, read its row, delete it.
    final trip = (await repo.trips()).single;
    Navigator.of(
      tester.element(find.byType(LostModeScreen)),
    ).popUntil((route) => route.isFirst);
    await openTripScreen(tester);
    await tester.tap(find.text('Stop'));
    final row = find.textContaining(RegExp(r' min · [\d.]+ k?m · \d+ stays?$'));
    await pumpUntilFound(tester, row);
    debugPrint('PAST_TRIP ${(row.evaluate().single.widget as Text).data}');
    await pumpFor(tester, const Duration(seconds: 6));
    await tester.ensureVisible(find.byIcon(Icons.history));
    await tester.tap(find.byIcon(Icons.history));
    await pumpUntilFound(tester, find.text('Delete trip'));
    await tester.ensureVisible(find.text('Delete trip'));
    await tester.tap(find.text('Delete trip'));
    await pumpUntilFound(tester, find.text('Delete this trip?'));
    debugPrint('DELETE_DIALOG');
    await pumpFor(tester, const Duration(seconds: 6));
    await tester.tap(find.text('Delete'));
    await pumpUntilFound(tester, find.text('Trip deleted'));
    expect(await repo.trips(), isEmpty);
    expect(await repo.items(tripId), isEmpty);
    expect(await repo.checks(tripId), isEmpty);
    expect(await repo.lostCases(tripId), isEmpty);
    expect(await container.read(positionBufferProvider).path(tripId), isEmpty);
    final photos = [?trip.fitcheckPhotoKey, ...trip.itemPhotoKeys];
    expect(photos, isNotEmpty);
    for (final key in photos) {
      expect(File(key.replaceFirst('local:', '')).existsSync(), isFalse);
    }
    debugPrint('TRIP_DELETED ${photos.length} photos');
  });
}
