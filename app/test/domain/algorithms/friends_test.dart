import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/algorithms/friends.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';

void main() {
  final now = DateTime.utc(2026, 12, 19, 12);
  const shopY = (lat: 28.63342, lng: 77.21664);

  Friend friend(
    String name, {
    FriendState state = FriendState.friends,
    GeoPoint? at,
    Duration age = const Duration(minutes: 10),
  }) => Friend(
    id: 'id-$name',
    name: name,
    state: state,
    location: at == null
        ? null
        : FriendLocation(lat: at.lat, lng: at.lng, at: now.subtract(age)),
  );

  group('TC-43 a position leaves the phone rounded (BR-11)', () {
    test('to 3 decimals, about 110 m', () {
      expect(coarsen((lat: 28.633417, lng: 77.216649)), (
        lat: 28.633,
        lng: 77.217,
      ));
      expect(coarsen((lat: -33.86785, lng: 151.20732)), (
        lat: -33.868,
        lng: 151.207,
      ));
    });
  });

  group('TC-44 friends nearest first (FR-9.4, FR-9.5)', () {
    test('accepted friends with a fresh position first, nearest first; then '
        'the rest by name; requests are not friends yet', () {
      final sorted = friendsByDistance(
        [
          friend('Zoya'),
          friend('Far', at: (lat: 28.70, lng: 77.10)),
          friend('Near', at: (lat: 28.634, lng: 77.217)),
          friend(
            'Stale',
            at: (lat: 28.6334, lng: 77.2166),
            age: const Duration(hours: 25),
          ),
          friend('Asked', state: FriendState.requested, at: shopY),
          friend('Asking', state: FriendState.incoming, at: shopY),
          friend('Bina'),
        ],
        shopY,
        now,
      );
      expect(sorted.map((f) => f.name), [
        'Near',
        'Far',
        'Bina',
        'Stale',
        'Zoya',
      ]);
    });

    test('without a place to compare with, everyone is by name', () {
      final sorted = friendsByDistance(
        [friend('Near', at: shopY), friend('Asha')],
        null,
        now,
      );
      expect(sorted.map((f) => f.name), ['Asha', 'Near']);
    });

    test('no accepted friends gives an empty list', () {
      expect(
        friendsByDistance(
          [friend('Asked', state: FriendState.requested)],
          shopY,
          now,
        ),
        isEmpty,
      );
    });

    test('a position is shown for 24 h, not a second longer', () {
      FriendLocation seen(Duration age) =>
          FriendLocation(lat: 1, lng: 1, at: now.subtract(age));
      expect(isFresh(seen(const Duration(hours: 24)), now), isTrue);
      expect(
        isFresh(seen(const Duration(hours: 24, seconds: 1)), now),
        isFalse,
      );
      expect(isFresh(null, now), isFalse);
    });

    test('pins only for accepted friends with a fresh position', () {
      final pins = friendsOnMap([
        friend('Near', at: shopY),
        friend('Stale', at: shopY, age: const Duration(days: 2)),
        friend('Asking', state: FriendState.incoming, at: shopY),
        friend('Bina'),
      ], now);
      expect(pins.map((f) => f.name), ['Near']);
    });
  });

  group('TC-45 the shared snapshot (FR-9.5)', () {
    final start = DateTime.utc(2026, 12, 19, 7, 10);
    final end = DateTime.utc(2026, 12, 19, 7, 40);
    PlaceCandidate candidate(String id, double estimate) => PlaceCandidate(
      place: Place(
        placeId: id,
        title: id,
        lat: 28.63,
        lng: 77.21,
        phone: '+91 11 2345 6789',
        categories: const ['shop'],
      ),
      distanceM: 10,
      nearby: const Duration(minutes: 5),
      estimate: estimate,
    );
    ShareSnapshot build({
      String itemName = 'silver jhumka',
      List<GeoPoint> path = const [],
      List<PlaceCandidate> places = const [],
    }) => buildShareSnapshot(
      itemName: itemName,
      windowStart: start,
      windowEnd: end,
      path: path,
      places: places,
    );

    test(
      'keeps at most 300 path points, in order, first and last included',
      () {
        final path = [
          for (var i = 0; i < 1000; i++) (lat: i / 1000, lng: 77.0),
        ];
        final thin = build(path: path).path;
        expect(thin, hasLength(maxSharedPathPoints));
        expect(thin.first, path.first);
        expect(thin.last, path.last);
        for (var i = 1; i < thin.length; i++) {
          expect(thin[i].lat, greaterThan(thin[i - 1].lat));
        }
      },
    );

    test('keeps a short path as it is', () {
      final path = [shopY, (lat: 28.634, lng: 77.217)];
      expect(build(path: path).path, path);
    });

    test('keeps the 5 most likely places, most likely first', () {
      final places = [
        for (final (i, e) in [0.05, 0.3, 0.1, 0.2, 0.15, 0.12, 0.08].indexed)
          candidate('p$i', e),
      ];
      expect(build(places: places).places.map((c) => c.place.placeId), [
        'p1',
        'p3',
        'p4',
        'p5',
        'p2',
      ]);
    });

    test(
      'clips text to what the server accepts and drops an over-long phone',
      () {
        final long = PlaceCandidate(
          place: Place(
            placeId: 'x',
            title: 'T' * 300,
            address: 'A' * 300,
            lat: 1,
            lng: 1,
            phone: '1' * 41,
          ),
          distanceM: 1,
          nearby: Duration.zero,
          estimate: 1,
        );
        final s = build(itemName: 'n' * 100, places: [long]);
        expect(s.itemName, hasLength(80));
        expect(s.places.single.place.title, hasLength(120));
        expect(s.places.single.place.address, hasLength(200));
        expect(s.places.single.place.phone, isNull);
      },
    );

    test('its JSON has no categories and reads back equal', () {
      final s = build(path: [shopY], places: [candidate('p', 1)]);
      final json = s.toJson();
      expect((json['places']! as List).single, isNot(contains('categories')));
      final back = ShareSnapshot.fromJson(json);
      expect(back.path, s.path);
      expect(back.places.single.place.placeId, 'p');
      expect(back.windowStart, start);
      expect(back.toJson(), json);
    });
  });

  group('TC-41 friend codes', () {
    test('case, spaces and dashes do not matter', () {
      expect(normaliseFriendCode(' k7q-2mx '), 'K7Q2MX');
      expect(normaliseFriendCode('K7Q 2MX'), 'K7Q2MX');
    });

    test('refuses a wrong length and characters codes never use', () {
      for (final bad in [
        '',
        'K7Q2M',
        'K7Q2MXX',
        'K7Q2M0',
        'K7Q2MI',
        'K7Q2M!',
      ]) {
        expect(normaliseFriendCode(bad), isNull, reason: bad);
      }
    });
  });
}
