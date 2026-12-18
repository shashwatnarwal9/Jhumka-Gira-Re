import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/algorithms/lost_window.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 15, 30);
  DateTime at(int minutes) => t0.add(Duration(minutes: minutes));
  final trip = Trip.start(id: 't1', at: t0, currentActive: null).valueOrNull!;
  final start = Check.startFitcheck(
    id: 'start',
    tripId: 't1',
    itemIds: const ['jhumka', 'keys'],
    at: t0,
  );

  Check departure(
    String id,
    int departedMin, {
    List<String>? present,
    List<String>? missing,
  }) {
    final pending = Check.departure(
      id: id,
      tripId: 't1',
      lat: 28.63,
      lng: 77.21,
      arrivedAt: at(departedMin - 12),
      departedAt: at(departedMin),
      placeName: id,
    );
    if (present == null && missing == null) return pending;
    return pending.answer(
      presentItemIds: present ?? const [],
      missingItemIds: missing ?? const [],
      at: at(departedMin + 1),
      via: AnsweredVia.app,
    );
  }

  group('A2 lost window (BR-6)', () {
    test('TC-10 present at start, All good leaving Cafe X, missing leaving '
        'Shop Y: the window is Cafe X departure to Shop Y departure', () {
      final cafe = departure('Cafe X', 40, present: ['jhumka', 'keys']);
      final shop = departure(
        'Shop Y',
        92,
        present: ['keys'],
        missing: ['jhumka'],
      );
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start, cafe, shop],
        now: at(100),
      )!;
      expect(window.start, at(40));
      expect(window.end, at(92));
      expect(window.lastPresent.id, 'Cafe X');
      expect(window.firstMissing?.id, 'Shop Y');
      expect(window.endsNow, isFalse);
      expect(window.pendingInside, isEmpty);
    });

    test("TC-11 no later missing mark: an active trip's window ends now", () {
      final cafe = departure('Cafe X', 40, present: ['jhumka', 'keys']);
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start, cafe],
        now: at(75),
      )!;
      expect(window.start, at(40));
      expect(window.end, at(75));
      expect(window.endsNow, isTrue);
      expect(window.firstMissing, isNull);
    });

    test("TC-11 an ended trip's window ends at the trip end", () {
      final ended = trip.end(at(80));
      final window = lostWindow(
        itemId: 'jhumka',
        trip: ended,
        checks: [start],
        now: at(200),
      )!;
      expect(window.start, t0);
      expect(window.end, at(80));
      expect(window.endsNow, isFalse);
    });

    test('TC-12 PENDING checks are not evidence, but are reported as a way '
        'to narrow the window', () {
      final cafe = departure('Cafe X', 40); // not answered
      final shop = departure('Shop Y', 92, missing: ['jhumka']);
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start, cafe, shop],
        now: at(100),
      )!;
      expect(window.start, t0, reason: 'falls back to the start fitcheck');
      expect(window.end, at(92));
      expect(window.pendingInside.map((c) => c.id), ['Cafe X']);
    });

    test('TC-12 answering the pending check recomputes the window', () {
      final cafe = departure('Cafe X', 40, present: ['jhumka', 'keys']);
      final shop = departure('Shop Y', 92, missing: ['jhumka']);
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start, cafe, shop],
        now: at(100),
      )!;
      expect(window.start, at(40));
      expect(window.pendingInside, isEmpty);
    });

    test('a later check with the item present moves the window start', () {
      final shop = departure('Shop Y', 60, missing: ['jhumka']);
      final mall = departure('Mall Z', 90, present: ['jhumka', 'keys']);
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start, shop, mall],
        now: at(120),
      )!;
      expect(window.lastPresent.id, 'Mall Z');
      expect(window.firstMissing, isNull);
      expect(window.end, at(120));
    });

    test(
      'with two missing marks the first one after the last present wins',
      () {
        final cafe = departure('Cafe X', 40, present: ['jhumka']);
        final shop = departure('Shop Y', 60, missing: ['jhumka']);
        final mall = departure('Mall Z', 90, missing: ['jhumka']);
        final window = lostWindow(
          itemId: 'jhumka',
          trip: trip,
          checks: [mall, shop, cafe, start], // any order
          now: at(120),
        )!;
        expect(window.start, at(40));
        expect(window.end, at(60));
      },
    );

    test('pending checks outside the window are not reported', () {
      final cafe = departure('Cafe X', 40, present: ['jhumka']);
      final shop = departure('Shop Y', 60, missing: ['jhumka']);
      final later = departure('Later', 90); // pending, after the window
      final early = departure('Early', 20); // pending, before the window
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start, early, cafe, shop, later],
        now: at(120),
      )!;
      expect(window.pendingInside, isEmpty);
    });

    test('an item never confirmed present has no window', () {
      expect(
        lostWindow(itemId: 'ghost', trip: trip, checks: [start], now: t0),
        isNull,
      );
      expect(
        lostWindow(itemId: 'jhumka', trip: trip, checks: const [], now: t0),
        isNull,
      );
    });
  });

  group('pathInWindow', () {
    PathPoint p(int minutes) =>
        PathPoint(lat: 28.63, lng: 77.21, t: at(minutes), accuracy: 5);

    test('keeps the points in the window and one on each side', () {
      final path = [p(0), p(10), p(30), p(45), p(60), p(80), p(95)];
      final cafe = departure('Cafe X', 40, present: ['jhumka']);
      final shop = departure('Shop Y', 70, missing: ['jhumka']);
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start, cafe, shop],
        now: at(100),
      )!;
      expect(pathInWindow(path, window).map((x) => x.t), [
        at(30),
        at(45),
        at(60),
        at(80),
      ]);
    });

    test('an empty path gives an empty segment', () {
      final window = lostWindow(
        itemId: 'jhumka',
        trip: trip,
        checks: [start],
        now: at(10),
      )!;
      expect(pathInWindow(const [], window), isEmpty);
    });
  });
}
