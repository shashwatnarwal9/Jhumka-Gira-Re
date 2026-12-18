// M4 exit check on a device: a replayed trip raises departure checks.
//
//   flutter test integration_test/departure_check_test.dart -d <device> \
//     --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 \
//     --dart-define=DWELL_MINUTES=1
//
// Grant POST_NOTIFICATIONS on install (adb shell pm grant). A watcher may tap
// "All good" in the real notification while the test waits; otherwise the
// test invokes the same background entry point itself and says so.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/bootstrap.dart';
import 'package:jhumka_gira_re/data/local_notifier.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TC-36 M4 exit: a replayed stay raises one named PENDING check; '
      '"All good" answers it', (tester) async {
    await bootstrap(overrides: devicePhotoOverrides);
    await openTripScreen(tester);
    await pumpUntilFound(tester, find.text('Tracking on'));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TripScreen)),
    );
    DepartureState departure() =>
        container.read(departureCheckControllerProvider);

    // Cafe X: 3 min walk + 12 min stay in the trace = about 95 s at speed 10.
    final deadline = DateTime.now().add(const Duration(minutes: 4));
    while (departure().departures.isEmpty &&
        DateTime.now().isBefore(deadline)) {
      await pumpFor(tester, const Duration(seconds: 2));
    }
    final check = departure().departures.first;
    expect(check.status, CheckStatus.pending);
    expect(check.placeName, 'Cafe X');
    expect(check.stayMinutes, greaterThanOrEqualTo(1));
    debugPrint('DEPARTURE_CHECK_RAISED ${check.id}');

    // A watcher can tap "All good" in the notification meanwhile.
    final tapDeadline = DateTime.now().add(const Duration(seconds: 60));
    Check current() => departure().checks.firstWhere((c) => c.id == check.id);
    while (current().isPending && DateTime.now().isBefore(tapDeadline)) {
      await pumpFor(tester, const Duration(seconds: 2));
    }
    if (current().isPending) {
      debugPrint('ALL_GOOD_PATH fallback: invoking the background handler');
      final tripId = container.read(departureCheckControllerProvider).tripId!;
      await onBackgroundNotificationAction(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: 'all_good',
          payload: '$tripId|${check.id}',
        ),
      );
      await container
          .read(departureCheckControllerProvider.notifier)
          .applyQuickAnswers();
      await pumpFor(tester, const Duration(seconds: 1));
    } else {
      debugPrint('ALL_GOOD_PATH notification tap');
    }
    final answered = current();
    expect(answered.status, CheckStatus.answered);
    expect(answered.answeredVia, AnsweredVia.notificationAction);
    expect(answered.missingItemIds, isEmpty);
    final items = await container
        .read(tripRepositoryProvider)
        .items(answered.tripId);
    expect(answered.presentItemIds.toSet(), {for (final i in items) i.id});
  });
}
