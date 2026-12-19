import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/algorithms/place_candidates.dart';
import 'package:jhumka_gira_re/domain/algorithms/stop_detector.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';

import '../../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  Place place(String id, double east, [double north = 0]) {
    final p = at(east, north);
    return Place(placeId: id, title: id, lat: p.lat, lng: p.lng);
  }

  // 0-300 m walk (4 min), 20 min still at 300 m, walk on to 600 m.
  final trace = Trace(t0)
    ..fix(0)
    ..walk(300)
    ..still(const Duration(minutes: 20))
    ..walk(300);
  final end = trace.now;

  group('place candidates (FR-7.1)', () {
    test('the place where the user stayed comes first, with its time nearby '
        'and its distance from the path', () {
      final candidates = candidatesAlong(
        [place('walked past', 100, 30), place('cafe', 300, 20)],
        trace.fixes,
        end: end,
      );
      expect(candidates.map((c) => c.place.placeId), ['cafe', 'walked past']);
      expect(candidates.first.nearby.inMinutes, inInclusiveRange(20, 22));
      expect(candidates.first.distanceM, closeTo(20, 1));
      expect(candidates.last.nearby.inMinutes, lessThanOrEqualTo(2));
    });

    test('TC-15 a place returned twice is listed once', () {
      final cafe = place('cafe', 300, 20);
      final candidates = candidatesAlong(
        [cafe, place('shop', 500, 10), cafe],
        trace.fixes,
        end: end,
      );
      expect(candidates.where((c) => c.place.placeId == 'cafe'), hasLength(1));
      expect(candidates, hasLength(2));
    });

    test('places more than 150 m from every window point are dropped', () {
      final candidates = candidatesAlong(
        [place('far', 300, 200), place('near', 300, 140)],
        trace.fixes,
        end: end,
      );
      expect(candidates.map((c) => c.place.placeId), ['near']);
    });

    test('a gap longer than 30 min counts as 30 min', () {
      final long = Trace(t0)
        ..fix(0)
        ..still(const Duration(hours: 2))
        ..walk(10);
      final c = candidatesAlong([place('bench', 0)], long.fixes, end: long.now);
      expect(c.single.nearby, const Duration(minutes: 30));
    });

    test('no window points or no places give no candidates', () {
      expect(candidatesAlong([place('cafe', 0)], const [], end: end), isEmpty);
      expect(candidatesAlong(const [], trace.fixes, end: end), isEmpty);
    });

    test('a candidate round-trips through the LostCase snapshot JSON', () {
      final c = candidatesAlong(
        [place('cafe', 300, 20)],
        trace.fixes,
        end: end,
      ).single;
      expect(PlaceCandidate.fromJson(c.toJson()), c);
    });
  });

  group('A4 loss score (FR-8.1)', () {
    PathPoint pt(double east, int minutes) {
      final p = at(east);
      return PathPoint(
        lat: p.lat,
        lng: p.lng,
        t: t0.add(Duration(minutes: minutes)),
        accuracy: 5,
      );
    }

    Stop stopAt(double east) => Stop(
      centre: at(east),
      arrivedAt: t0,
      departedAt: t0.add(const Duration(minutes: 10)),
    );

    test('worked example: 25 min at the cafe, then 1 min at the shop 80 m '
        'away', () {
      // score = Σ dt · exp(-d / 40 m) over the window points:
      //   cafe: 1500 s · e^0  + 60 s · e^-2 = 1508.12
      //   shop: 1500 s · e^-2 + 60 s · e^0  =  263.00
      // estimate = score / Σ score = 85.15 % and 14.85 %.
      final candidates = candidatesAlong(
        [place('shop', 80), place('cafe', 0)],
        [pt(0, 0), pt(80, 25)],
        end: t0.add(const Duration(minutes: 26)),
      );
      expect(candidates.map((c) => c.place.placeId), ['cafe', 'shop']);
      expect(candidates.first.estimate, closeTo(0.8515, 0.0005));
      expect(candidates.last.estimate, closeTo(0.1485, 0.0005));
    });

    test('TC-14 a 25-min cafe ranks above a shop only walked past, even '
        'one nearer the path', () {
      final walk = Trace(t0)
        ..fix(0)
        ..walk(300)
        ..still(const Duration(minutes: 25))
        ..walk(300);
      final candidates = candidatesAlong(
        [place('shop', 100, 5), place('cafe', 300, 30)],
        walk.fixes,
        end: walk.now,
      );
      expect(candidates.map((c) => c.place.placeId), ['cafe', 'shop']);
      expect(candidates.last.distanceM, lessThan(candidates.first.distanceM));
      expect(candidates.first.estimate, greaterThan(0.8));
    });

    test('a stop with no place within 60 m is a candidate without a phone; '
        'a stop with one is not', () {
      final candidates = candidatesAlong(
        [place('cafe', 300, 20)],
        trace.fixes,
        stops: [stopAt(300), stopAt(600)],
        end: end,
      );
      final unlisted = candidates.where((c) => c.place.isUnlistedStop);
      expect(unlisted, hasLength(1));
      expect(unlisted.single.distanceM, closeTo(0, 1));
      expect(unlisted.single.place.telUri, isNull);
      expect(candidates, hasLength(2));
    });

    test('estimates add up to 1', () {
      final candidates = candidatesAlong(
        [place('a', 100, 30), place('b', 300, 20), place('c', 500, 10)],
        trace.fixes,
        stops: [stopAt(600)],
        end: end,
      );
      final sum = candidates.fold<double>(0, (s, c) => s + c.estimate);
      expect(sum, closeTo(1, 1e-9));
    });

    test('a window with no time in it gives estimates of 0, not NaN', () {
      final c = candidatesAlong([place('cafe', 0)], [pt(0, 0)], end: t0);
      expect(c.single.estimate, 0);
    });

    test('a snapshot saved before A4 (no estimate) decodes as 0', () {
      final json = candidatesAlong(
        [place('cafe', 300, 20)],
        trace.fixes,
        end: end,
      ).single.toJson()..remove('estimate');
      expect(PlaceCandidate.fromJson(json).estimate, 0);
    });
  });

  group('contact links (FR-7.2, FR-7.3)', () {
    const cafe = Place(
      placeId: 'p',
      title: 'Cafe X',
      lat: 28.6,
      lng: 77.2,
      phone: '+91 (11) 2345-6789',
    );

    test('Call is a tel: link with the number', () {
      expect(cafe.telUri, Uri.parse('tel:+911123456789'));
    });

    test(
      'TC-16 WhatsApp keeps only the digits and URL-encodes the message',
      () {
        final uri = cafe.whatsAppUri('Lost my jhumka & keys? 4:10 PM, 18 Dec')!;
        expect(uri.scheme, 'https');
        expect(uri.host, 'wa.me');
        expect(uri.path, '/911123456789');
        expect(
          uri.toString(),
          'https://wa.me/911123456789?text=Lost%20my%20jhumka%20%26%20keys%3F'
          '%204%3A10%20PM%2C%2018%20Dec',
        );
        expect(
          uri.queryParameters['text'],
          'Lost my jhumka & keys? 4:10 PM, 18 Dec',
        );
      },
    );

    test('TC-16 no phone (or no digits) means no Call or WhatsApp link', () {
      const noPhone = Place(placeId: 'p', title: 'Stall', lat: 28.6, lng: 77.2);
      const junk = Place(
        placeId: 'q',
        title: 'Stall',
        lat: 28.6,
        lng: 77.2,
        phone: 'n/a',
      );
      for (final p in [noPhone, junk]) {
        expect(p.telUri, isNull);
        expect(p.whatsAppUri('hi'), isNull);
      }
    });
  });
}
