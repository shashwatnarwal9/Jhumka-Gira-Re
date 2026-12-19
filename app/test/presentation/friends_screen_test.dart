import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/presentation/screens/friends_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/share_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/open_url.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

import '../helpers/fakes.dart';
import '../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 19, 10);
  DateTime min(int m) => t0.add(Duration(minutes: m));

  late FakeClock clock;
  late FakeSocialService social;
  late RecordTripRepository repo;
  late MemoryPositionBuffer buffer;
  late List<({List<PathPoint> segment, List<MapPin> pins})> maps;
  late List<Uri> opened;

  setUp(() {
    clock = FakeClock(min(60));
    social = FakeSocialService(clock: clock);
    repo = RecordTripRepository(MemoryLocalStore());
    buffer = MemoryPositionBuffer();
    maps = [];
    opened = [];
  });

  Widget app(Widget home) => ProviderScope(
    retry: (_, _) => null,
    overrides: [
      ...fakeAppOverrides(
        clock: clock,
        repository: repo,
        buffer: buffer,
        social: social,
        idPrefix: 'case',
      ),
      openUrlProvider.overrideWithValue((uri) async {
        opened.add(uri);
        return true;
      }),
      lostMapBuilderProvider.overrideWithValue((path, segment, pins) {
        maps.add((segment: segment, pins: pins));
        return const SizedBox.expand();
      }),
    ],
    child: MaterialApp(home: home),
  );

  Future<void> named(WidgetTester tester) async {
    await tester.pumpWidget(app(const FriendsScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Riya');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  group('TC-47 Friends screen (FR-9.1 to FR-9.4)', () {
    testWidgets('a name first (Continue needs one), then the friend code', (
      tester,
    ) async {
      await tester.pumpWidget(app(const FriendsScreen()));
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Continue');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'Riya');
      await tester.pump();
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.text('K7Q2MX'), findsOneWidget);
      expect(find.textContaining('Your friend code, Riya'), findsOneWidget);
      final sharing = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(sharing.value, isFalse, reason: 'off by default (FR-9.3)');
    });

    testWidgets('TC-44 only accepted friends with a fresh position are pins', (
      tester,
    ) async {
      await named(tester);
      expect(maps.last.pins.map((p) => (p.id, p.kind)), [
        ('demo-asha', PinKind.friend),
      ]);
      await tester.scrollUntilVisible(
        find.text('Seen 4 min ago'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Seen 4 min ago'), findsOneWidget);
    });

    testWidgets('a position older than 24 h is not shown (FR-9.3)', (
      tester,
    ) async {
      clock.advance(const Duration(hours: 25));
      await named(tester);
      expect(maps, isEmpty, reason: 'no friend to show, so no map');
      await tester.scrollUntilVisible(
        find.text('Asha'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Not sharing their location'), findsOneWidget);
    });

    testWidgets('a request is accepted from the list', (tester) async {
      await named(tester);
      expect(find.text('Wants to be your friend'), findsOneWidget);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(find.text('Wants to be your friend'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Not sharing their location'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Not sharing their location'), findsOneWidget);
    });

    testWidgets('TC-43 switching sharing on sends one rounded position', (
      tester,
    ) async {
      await named(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      expect(social.presence, [(lat: 28.633, lng: 77.217)]);
    });

    testWidgets('a malformed code is refused without a call; an unknown one '
        'says so', (tester) async {
      await named(tester);
      final code = find.widgetWithText(TextField, "A friend's code");
      await tester.enterText(code, 'K7Q2M0');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text(ErrorCode.validationError.userMessage), findsOneWidget);
      expect(social.calls, isNot(contains('addFriend')));

      await tester.enterText(code, 'b3nr 8t');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(
        find.text(ErrorCode.friendCodeUnknown.userMessage),
        findsOneWidget,
      );
    });

    testWidgets('offline: an error with Retry, which loads the list', (
      tester,
    ) async {
      social.failing['overview'] = ErrorCode.networkOffline;
      await tester.pumpWidget(app(const FriendsScreen()));
      await tester.pumpAndSettle();
      expect(find.text(ErrorCode.networkOffline.userMessage), findsOneWidget);

      social.failing.remove('overview');
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Your name'), findsOneWidget);
    });
  });

  group('TC-48 ask a friend from Lost Mode, then chat (FR-9.5, FR-9.6)', () {
    setUp(() async {
      await repo.saveTrip(
        Trip.start(id: 't1', at: t0, currentActive: null).valueOrNull!,
      );
      await repo.saveItems(const [
        Item(
          id: 'jhumka',
          tripId: 't1',
          name: 'silver jhumka',
          category: ItemCategory.earrings,
        ),
      ]);
      await repo.saveCheck(
        Check.startFitcheck(
          id: 'start',
          tripId: 't1',
          itemIds: const ['jhumka'],
          at: t0,
        ),
      );
      await repo.saveCheck(
        Check.departure(
          id: 'shop',
          tripId: 't1',
          lat: origin.lat,
          lng: origin.lng,
          arrivedAt: min(30),
          departedAt: min(50),
          placeName: 'Shop Y',
        ).answer(
          presentItemIds: const [],
          missingItemIds: const ['jhumka'],
          at: min(51),
          via: AnsweredVia.app,
        ),
      );
      final trace = Trace(t0)
        ..fix(0)
        ..walk(300)
        ..still(const Duration(minutes: 30));
      for (final p in trace.fixes) {
        await buffer.append('t1', p);
      }
    });

    Future<void> askAsha(WidgetTester tester) async {
      await social.setProfile(name: 'Riya');
      await tester.pumpWidget(
        app(const LostModeScreen(tripId: 't1', itemId: 'jhumka')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ask a friend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha'));
      await tester.pumpAndSettle();
    }

    testWidgets('the friend gets the path and the places; the chat works', (
      tester,
    ) async {
      await askAsha(tester);

      expect(find.byType(ShareScreen), findsOneWidget);
      expect(find.text('Looking for silver jhumka'), findsOneWidget);
      expect(find.text('You asked Asha to look'), findsOneWidget);
      expect(maps.last.segment, isNotEmpty);
      expect(maps.last.pins.every((p) => p.kind == PinKind.place), isTrue);
      expect(social.shared.single.itemName, 'silver jhumka');
      expect(
        find.text('No messages yet. Say where you will look.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'Can you check Shop Y?');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Can you check Shop Y?'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      // Asha answers; the next refresh (every 5 s) shows it.
      clock.advance(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining("I'm nearby"), findsOneWidget);
    });

    testWidgets('a failed send keeps the typed text and says why', (
      tester,
    ) async {
      await askAsha(tester);
      social.failing['sendMessage'] = ErrorCode.networkOffline;
      await tester.enterText(find.byType(TextField), 'hello?');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text(ErrorCode.networkOffline.userMessage), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'hello?',
      );
    });

    testWidgets('ending the search closes it for both', (tester) async {
      await askAsha(tester);
      await tester.tap(find.byTooltip('End search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End search'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareScreen), findsNothing);
      expect((await social.overview()).valueOrNull!.shares, isEmpty);
    });

    testWidgets('without friends the sheet says how to add some', (
      tester,
    ) async {
      await social.removeFriend('demo-asha');
      await tester.pumpWidget(
        app(const LostModeScreen(tripId: 't1', itemId: 'jhumka')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ask a friend'));
      await tester.pumpAndSettle();
      expect(find.text('No friends to ask yet'), findsOneWidget);
      expect(social.calls, isNot(contains('shareLost')));
    });

    testWidgets('a search that ended elsewhere says so', (tester) async {
      await tester.pumpWidget(app(const ShareScreen(shareId: 'gone')));
      await tester.pumpAndSettle();
      expect(find.text('This search has ended.'), findsOneWidget);
      expect(find.byTooltip('End search'), findsNothing);
    });
  });
}
