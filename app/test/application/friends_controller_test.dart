import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/application/lost_mode_controller.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';

import '../helpers/fakes.dart';
import '../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 19, 10);
  DateTime min(int m) => t0.add(Duration(minutes: m));

  late FakeClock clock;
  late FakeSocialService social;
  late FakeLocationSource location;
  late RecordTripRepository repo;
  late MemoryPositionBuffer buffer;

  setUp(() {
    clock = FakeClock(min(60));
    social = FakeSocialService(clock: clock);
    location = FakeLocationSource();
    repo = RecordTripRepository(MemoryLocalStore());
    buffer = MemoryPositionBuffer();
  });

  ProviderContainer container() {
    final c = testContainer(
      clock: clock,
      social: social,
      location: location,
      repository: repo,
      buffer: buffer,
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<SocialOverview> overview(ProviderContainer c) =>
      c.read(friendsControllerProvider.future);

  FriendsController friends(ProviderContainer c) =>
      c.read(friendsControllerProvider.notifier);

  group('FriendsController (FR-9.1, FR-9.2)', () {
    test('TC-41 picking a name gives the friend code', () async {
      final c = container();
      expect((await overview(c)).profile, isNull);
      expect(await friends(c).setName('  Riya '), isA<Ok<void>>());
      expect(
        (await overview(c)).profile,
        const SocialProfile(
          name: 'Riya',
          code: 'K7Q2MX',
          sharing: false,
        ),
      );
    });

    test('TC-41 a code that cannot be one is refused without a call; an '
        'unknown one is FRIEND_CODE_UNKNOWN', () async {
      final c = container();
      await friends(c).setName('Riya');
      final bad = await friends(c).add('K7Q2M0');
      expect(bad.errorOrNull?.code, ErrorCode.validationError);
      expect(social.calls, isNot(contains('addFriend')));
      final unknown = await friends(c).add('b3nr-8t');
      expect(unknown.errorOrNull?.code, ErrorCode.friendCodeUnknown);
    });

    test('TC-42 accepting a request makes them a friend', () async {
      final c = container();
      await friends(c).accept('demo-kabir');
      final kabir = (await overview(c)).friends.firstWhere(
        (f) => f.id == 'demo-kabir',
      );
      expect(kabir.state, FriendState.friends);
      expect((await overview(c)).incomingCount, 0);
    });

    test('a failed change is returned and the list stays as it was', () async {
      final c = container();
      final before = await overview(c);
      social.failing['setProfile'] = ErrorCode.networkOffline;
      final result = await friends(c).setName('Riya');
      expect(result.errorOrNull?.code, ErrorCode.networkOffline);
      expect(await overview(c), before);
    });
  });

  group('TC-43 presence (FR-9.3, BR-11)', () {
    Future<ProviderContainer> sharing({required bool on}) async {
      final c = container();
      await friends(c).setName('Riya');
      if (on) await friends(c).setSharing(on: true);
      return c;
    }

    test('switching sharing on sends one rounded position at once', () async {
      location.here = (lat: 28.633417, lng: 77.216649);
      await sharing(on: true);
      expect(social.presence, [(lat: 28.633, lng: 77.217)]);
    });

    test('is sent at most once every 5 minutes', () async {
      final c = await sharing(on: true);
      final presence = c.read(presenceControllerProvider);
      await presence.update();
      expect(social.presence, hasLength(1));
      clock.advance(const Duration(minutes: 5));
      await presence.update();
      expect(social.presence, hasLength(2));
    });

    test('trip fixes are sent through the same throttle, rounded', () async {
      final c = await sharing(on: true);
      await c.read(presenceControllerProvider).update(force: true);
      final tracking = c.read(trackingControllerProvider.notifier);
      final trip = Trip.start(id: 't1', at: t0, currentActive: null);
      await tracking.start(trip.valueOrNull!);
      clock.advance(const Duration(minutes: 1));
      location.emit(walkFix(clock.now(), 0));
      await pumpEventQueue();
      expect(social.presence, hasLength(2), reason: 'within 5 min of the last');
      clock.advance(const Duration(minutes: 5));
      location.emit(walkFix(clock.now(), 1));
      await pumpEventQueue();
      expect(social.presence, hasLength(3));
      expect(social.presence.last, (lat: 28.632, lng: 77.217));
      await tracking.stop();
    });

    test('nothing is sent while sharing is off', () async {
      final c = await sharing(on: false);
      await c.read(presenceControllerProvider).update(force: true);
      expect(social.presence, isEmpty);
      expect(location.currentCalls, 0);
    });

    test(
      'without location permission nothing is sent and nothing is asked',
      () async {
        location.access = LocationAccess.denied;
        final c = await sharing(on: true);
        await c.read(presenceControllerProvider).update(force: true);
        expect(social.presence, isEmpty);
        expect(location.requests, 0);
      },
    );

    test('no fix in time sends nothing', () async {
      location.here = null;
      await sharing(on: true);
      expect(social.presence, isEmpty);
    });

    test(
      'offline: one attempt, then the 5 minutes apply to retries too',
      () async {
        social.failing['setPresence'] = ErrorCode.networkOffline;
        final c = await sharing(on: true);
        await c.read(presenceControllerProvider).update();
        expect(social.presence, hasLength(1));
      },
    );
  });

  group('asking a friend about a lost item (FR-9.5)', () {
    const args = (tripId: 't1', itemId: 'jhumka');

    Future<void> seedLostJhumka() async {
      await repo.saveTrip(
        Trip.start(id: 't1', at: t0, currentActive: null).valueOrNull!,
      );
      await repo.saveItems([
        const Item(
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
    }

    test('TC-48 shares the window, its path and the places found', () async {
      await seedLostJhumka();
      final c = container()
        ..listen(lostModeControllerProvider(args), (_, _) {})
        ..listen(lostPlacesProvider(args), (_, _) {});
      await c.read(lostPlacesProvider(args).future);
      await friends(c).setName('Riya');

      final id = await friends(c).askFriend(args, 'demo-asha');

      expect(id.valueOrNull, isNotNull);
      final snapshot = social.shared.single;
      expect(snapshot.itemName, 'silver jhumka');
      expect(snapshot.windowStart, t0);
      expect(snapshot.windowEnd, min(50));
      expect(snapshot.path, isNotEmpty);
      final listed = (await overview(c)).shares.single;
      expect((listed.withName, listed.mine), ('Asha', true));
    });

    test('TC-48 a pending request cannot be asked (NOT_FRIENDS)', () async {
      await seedLostJhumka();
      final c = container()
        ..listen(lostModeControllerProvider(args), (_, _) {});
      await friends(c).setName('Riya');
      final result = await friends(c).askFriend(args, 'demo-kabir');
      expect(result.errorOrNull?.code, ErrorCode.notFriends);
      expect((await overview(c)).shares, isEmpty);
    });

    test(
      'TC-44 friends to ask are nearest to the likeliest place first',
      () async {
        await seedLostJhumka();
        final c = container();
        await friends(c).accept('demo-kabir');
        c.listen(lostPlacesProvider(args), (_, _) {});
        final ask = await c.read(friendsToAskProvider(args).future);
        // Asha shares a position; Kabir does not, so he comes after her.
        expect(ask.map((f) => f.name), ['Asha', 'Kabir']);
      },
    );
  });

  group('ShareController (FR-9.6)', () {
    Future<(ProviderContainer, String)> openShare() async {
      final c = container();
      await friends(c).setName('Riya');
      final id = (await social.shareLost(
        friendId: 'demo-asha',
        tripId: 't1',
        snapshot: ShareSnapshot(
          itemName: 'silver jhumka',
          windowStart: t0,
          windowEnd: min(50),
        ),
      )).valueOrNull!;
      c.listen(shareControllerProvider(id), (_, _) {});
      await c.read(shareControllerProvider(id).future);
      return (c, id);
    }

    test(
      'TC-46 a sent message shows at once; the reply comes with a refresh',
      () async {
        final (c, id) = await openShare();
        final share = c.read(shareControllerProvider(id).notifier);
        expect(await share.send('  Can you check Shop Y? '), isA<Ok<void>>());
        expect(
          c
              .read(shareControllerProvider(id))
              .value!
              .messages
              .map((m) => m.text),
          ['Can you check Shop Y?'],
        );
        clock.advance(const Duration(seconds: 10));
        c.invalidate(shareControllerProvider(id));
        final refreshed = await c.read(shareControllerProvider(id).future);
        expect(refreshed.messages.map((m) => (m.name, m.mine)), [
          ('Riya', true),
          ('Asha', false),
        ]);
      },
    );

    test('TC-46 a failed send changes nothing and returns the error', () async {
      final (c, id) = await openShare();
      social.failing['sendMessage'] = ErrorCode.networkOffline;
      final result = await c
          .read(shareControllerProvider(id).notifier)
          .send('hello');
      expect(result.errorOrNull?.code, ErrorCode.networkOffline);
      expect(c.read(shareControllerProvider(id)).value!.messages, isEmpty);
    });

    test('an empty message is refused without a call', () async {
      final (c, id) = await openShare();
      final result = await c
          .read(shareControllerProvider(id).notifier)
          .send('   ');
      expect(result.errorOrNull?.code, ErrorCode.validationError);
      expect(social.calls, isNot(contains('sendMessage')));
    });

    test('ending it removes it from the list', () async {
      final (c, id) = await openShare();
      expect(
        await c.read(shareControllerProvider(id).notifier).end(),
        isA<Ok<void>>(),
      );
      expect((await overview(c)).shares, isEmpty);
    });

    test('a search that ended elsewhere is FORBIDDEN when opened', () async {
      final c = container()..listen(shareControllerProvider('gone'), (_, _) {});
      await expectLater(
        c.read(shareControllerProvider('gone').future),
        throwsA(
          isA<AppError>().having((e) => e.code, 'code', ErrorCode.forbidden),
        ),
      );
    });
  });

  group('deleting a trip (FR-2.5 with F9)', () {
    Future<ProviderContainer> endedTrip() async {
      final c = container();
      final trip = Trip.start(
        id: 't1',
        at: t0,
        currentActive: null,
      ).valueOrNull!.end(min(30));
      await repo.saveTrip(trip);
      await c.read(tripControllerProvider.future);
      return c;
    }

    test('also deletes the searches shared about it', () async {
      final c = await endedTrip();
      expect(
        await c.read(tripControllerProvider.notifier).deleteTrip('t1'),
        isA<Ok<void>>(),
      );
      expect(social.calls, contains('deleteTripShares'));
      expect(await repo.trips(), isEmpty);
    });

    test('stops, keeping the trip, when they cannot be deleted', () async {
      final c = await endedTrip();
      social.failing['deleteTripShares'] = ErrorCode.networkOffline;
      final result = await c
          .read(tripControllerProvider.notifier)
          .deleteTrip('t1');
      expect(result.errorOrNull?.code, ErrorCode.networkOffline);
      expect(await repo.trips(), hasLength(1));
    });
  });
}
