import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/algorithms/place_candidates.dart';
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

  group('place candidates (FR-7.1, interim FR-8.1 order)', () {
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
