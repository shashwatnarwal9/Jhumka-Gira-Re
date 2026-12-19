// M9 exit check on a device, local mode (no backend): the demo friends
// world. Pick a name, switch sharing on, see Asha on the real map, accept
// Kabir. Then a lost jhumka on a seeded, ended trip: Lost Mode lists the
// places with Call and no WhatsApp button; "Ask a friend" shares the search
// with Asha; the shared search shows the path and the places on the map; a
// message is sent and Asha's reply arrives with the 5 s refresh; ending the
// search closes it for both.
//
//   adb uninstall com.jhumkagirare.jhumka_gira_re   # fresh database
//   flutter test integration_test/friends_test.dart -d <device> \
//     --dart-define=LOCATION_SOURCE=replay
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/bootstrap.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/presentation/screens/friends_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/home_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/share_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TC-47, TC-48 M9 exit: friends on the map, ask a friend from '
      'Lost Mode, chat', (tester) async {
    await bootstrap(overrides: devicePhotoOverrides);
    await pumpUntilFound(tester, find.byTooltip('Friends'));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );

    // FR-9.1 to FR-9.4 on the Friends screen.
    await tester.tap(find.byTooltip('Friends'));
    await pumpUntilFound(tester, find.text('Your name'));
    await tester.enterText(find.byType(TextField), 'Riya');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await pumpUntilFound(tester, find.text('K7Q2MX'));
    await tester.tap(find.byType(SwitchListTile));
    await pumpFor(tester, const Duration(seconds: 2));
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    await tester.tap(find.text('Accept'));
    await pumpFor(tester, const Duration(seconds: 2));
    expect(find.text('Wants to be your friend'), findsNothing);
    // Time for the map tiles and an external screenshot.
    await pumpFor(tester, const Duration(seconds: 12));
    debugPrint('FRIENDS_MAP');
    await pumpFor(tester, const Duration(seconds: 6));
    Navigator.of(tester.element(find.byType(FriendsScreen))).pop();
    await pumpUntilFound(tester, find.byTooltip('Friends'));

    // A lost jhumka between Cafe X (all good) and Shop Y (missing).
    final repo = container.read(tripRepositoryProvider);
    final buffer = container.read(positionBufferProvider);
    final t0 = DateTime.now().toUtc().subtract(const Duration(hours: 1));
    DateTime at(int minutes) => t0.add(Duration(minutes: minutes));
    const tripId = 'm9-trip';
    const cafe = (lat: 28.631470, lng: 77.214560);
    const shop = (lat: 28.633420, lng: 77.216640);
    await repo.saveTrip(
      Trip.start(
        id: tripId,
        at: t0,
        currentActive: null,
      ).valueOrNull!.end(at(40)),
    );
    await repo.saveItems(const [
      Item(
        id: 'm9-jhumka',
        tripId: tripId,
        name: 'silver jhumka, left ear',
        category: ItemCategory.earrings,
      ),
    ]);
    await repo.saveCheck(
      Check.startFitcheck(
        id: 'm9-start',
        tripId: tripId,
        itemIds: const ['m9-jhumka'],
        at: t0,
      ),
    );
    await repo.saveCheck(
      Check.departure(
        id: 'm9-cafe',
        tripId: tripId,
        lat: cafe.lat,
        lng: cafe.lng,
        arrivedAt: t0,
        departedAt: at(10),
        placeName: 'Cafe X',
      ).answer(
        presentItemIds: const ['m9-jhumka'],
        missingItemIds: const [],
        at: at(11),
        via: AnsweredVia.app,
      ),
    );
    await repo.saveCheck(
      Check.departure(
        id: 'm9-shop',
        tripId: tripId,
        lat: shop.lat,
        lng: shop.lng,
        arrivedAt: at(20),
        departedAt: at(35),
        placeName: 'Shop Y',
      ).answer(
        presentItemIds: const [],
        missingItemIds: const ['m9-jhumka'],
        at: at(36),
        via: AnsweredVia.app,
      ),
    );
    // Cafe X to Shop Y in 10 min, then 15 min at Shop Y.
    for (var i = 0; i <= 20; i++) {
      await buffer.append(
        tripId,
        PathPoint(
          lat: cafe.lat + (shop.lat - cafe.lat) * i / 20,
          lng: cafe.lng + (shop.lng - cafe.lng) * i / 20,
          t: at(10).add(Duration(seconds: i * 30)),
          accuracy: 8,
        ),
      );
    }
    for (var i = 1; i <= 15; i++) {
      await buffer.append(
        tripId,
        PathPoint(
          lat: shop.lat,
          lng: shop.lng,
          t: at(20 + i),
          accuracy: 8,
        ),
      );
    }

    // FR-7.2 with FR-7.3 withdrawn: Call only.
    unawaited(
      Navigator.of(tester.element(find.byType(HomeScreen))).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const LostModeScreen(tripId: tripId, itemId: 'm9-jhumka'),
        ),
      ),
    );
    await pumpUntilFound(tester, find.byTooltip('Call'));
    expect(find.byTooltip('WhatsApp'), findsNothing);
    expect(find.textContaining('(left Shop Y, missing)'), findsOneWidget);
    await pumpFor(tester, const Duration(seconds: 12));
    debugPrint('LOST_MODE_PLACES');
    await pumpFor(tester, const Duration(seconds: 6));

    // FR-9.5: ask Asha (the only friend sharing a position, so first).
    await tester.tap(find.byTooltip('Ask a friend'));
    await pumpUntilFound(tester, find.text('Ask a friend to look'));
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('Asha')),
      findsOneWidget,
    );
    debugPrint('ASK_SHEET');
    await pumpFor(tester, const Duration(seconds: 5));
    await tester.tap(find.text('Asha'));
    await pumpUntilFound(
      tester,
      find.text('Looking for silver jhumka, left ear'),
    );
    expect(find.byType(ShareScreen), findsOneWidget);

    // FR-9.6: the chat, and Asha's reply with the next refresh.
    await tester.enterText(
      find.byType(TextField),
      'Can you check Shop Y? Near the counter.',
    );
    await tester.tap(find.byTooltip('Send'));
    await pumpUntilFound(
      tester,
      find.text('Can you check Shop Y? Near the counter.'),
    );
    final sent = DateTime.now();
    await pumpUntilFound(tester, find.textContaining("I'm nearby"));
    debugPrint(
      'SHARE_CHAT reply after ${DateTime.now().difference(sent).inSeconds} s',
    );
    await pumpFor(tester, const Duration(seconds: 12));

    await tester.tap(find.byTooltip('End search'));
    await pumpUntilFound(tester, find.text('End this search?'));
    await tester.tap(find.text('End search'));
    await pumpUntilFound(tester, find.byType(LostModeScreen));
    final overview = await container.read(socialServiceProvider).overview();
    expect(overview.valueOrNull!.shares, isEmpty);
    debugPrint('SHARE_ENDED');
  });
}
