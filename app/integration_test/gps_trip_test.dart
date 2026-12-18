// FR-3.2 on an emulator: real geolocator source with its foreground service.
// While it runs, grant location right after install (adb shell pm grant <pkg>
// android.permission.ACCESS_FINE_LOCATION / ...COARSE_LOCATION) and feed
// fixes through the gps test provider (adb shell cmd location providers
// set-test-provider-location gps --location <lat>,<lng> --accuracy 5).
//
//   flutter test integration_test/gps_trip_test.dart -d <device>
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/bootstrap.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TC-30 FR-3.2 GPS trip tracks through the foreground service', (
    tester,
  ) async {
    await bootstrap(overrides: devicePhotoOverrides);
    await openTripScreen(tester);
    // Permission is granted from outside (adb pm grant) right after install;
    // if the rationale won the race, "Allow location" now succeeds without a
    // system dialog.
    final allow = find.text('Allow location');
    if (allow.evaluate().isNotEmpty) await tester.tap(allow);
    await pumpUntilFound(tester, find.text('Tracking on'));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TripScreen)),
    );
    final end = DateTime.now().add(const Duration(seconds: 90));
    while (container.read(trackingControllerProvider).path.length < 3 &&
        DateTime.now().isBefore(end)) {
      await pumpFor(tester, const Duration(seconds: 1));
    }
    expect(
      container.read(trackingControllerProvider).path.length,
      greaterThanOrEqualTo(3),
      reason: 'geo fixes injected with adb reach the path',
    );
    await tester.tap(find.text('Stop'));
    await pumpUntilFound(tester, find.text('Past trips'));
  });
}
