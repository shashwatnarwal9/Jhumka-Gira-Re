// M2 exit check on a device/emulator: a replayed trip draws on the map.
//
//   flutter test integration_test/replay_trip_test.dart -d <device> \
//     --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=30
//
// Grant notifications first (adb shell pm grant <pkg>
// android.permission.POST_NOTIFICATIONS), or Android 13+ shows its dialog.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/bootstrap.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TC-29 FR-3.5 replay trip is tracked and drawn on the map', (
    tester,
  ) async {
    await bootstrap(overrides: devicePhotoOverrides);
    await openTripScreen(tester);
    // Tracking starts asynchronously once the trip screen is visible.
    await pumpUntilFound(tester, find.text('Tracking on'));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TripScreen)),
    );
    await pumpFor(tester, const Duration(seconds: 40));
    final state = container.read(trackingControllerProvider);
    expect(state.tracking, isTrue);
    expect(
      state.path.length,
      greaterThan(10),
      reason: 'replayed fixes reach the map path',
    );
    expect(
      state.path.every((p) => p.accuracy <= 50),
      isTrue,
      reason: 'the 80 m fix in the trace is discarded',
    );

    await tester.tap(find.text('Stop'));
    await pumpUntilFound(tester, find.text('Past trips'));
  });
}
