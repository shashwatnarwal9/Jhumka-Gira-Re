import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/domain/algorithms/departure_detector.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';

import '../../helpers/trace.dart';

typedef Emitted = ({DepartureEvent event, PathPoint at});

List<Emitted> run(
  List<PathPoint> fixes, {
  Duration dwell = const Duration(minutes: 10),
}) {
  final detector = DepartureDetector(dwell: dwell);
  return [
    for (final f in fixes)
      if (detector.onFix(f) case final e?) (event: e, at: f),
  ];
}

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  group('A6 stay and leave detection (TC-17)', () {
    test('TC-17 walking for 30 minutes never raises a check', () {
      final trace = Trace(t0)..fix(0);
      for (var i = 0; i < 225; i++) {
        trace.walk(10);
      }
      expect(run(trace.fixes), isEmpty);
    });

    test('TC-17 a 9-minute stay raises no check', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 8))
        ..walk(300);
      expect(run(trace.fixes), isEmpty);
    });

    test('TC-17 a 12-minute stay, then leaving: exactly one check', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200);
      final atStay = trace.now;
      trace
        ..still(const Duration(minutes: 11))
        ..walk(300);
      final emitted = run(trace.fixes);
      expect(emitted, hasLength(1));
      final event = emitted.single.event;
      expect(distanceM(event.centre, at(200)), lessThan(10));
      // 11 min still plus the walk inside 40 m on either side. How much of the
      // approach counts depends on where the previous walking stay ended; a
      // stop made before that stay's leave was confirmed is kept by the
      // outside-run replay.
      expect(event.stayMinutes, inInclusiveRange(11, 12));
      expect(
        atStay.difference(event.arrivedAt).inSeconds,
        inInclusiveRange(0, 40),
      );
      final stillEnd = atStay.add(const Duration(minutes: 11));
      expect(
        event.departedAt.difference(stillEnd).inSeconds,
        inInclusiveRange(1, 48),
      );
      // Confirmed by the second consecutive fix beyond 75 m.
      expect(
        distanceM(emitted.single.at.geo, at(200)),
        inInclusiveRange(80, 100),
      );
    });

    test('TC-17 40 m GPS jitter during a stay is not a leave', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200);
      final atStay = trace.now;
      trace
        ..still(const Duration(minutes: 3))
        ..jitter(north: 38)
        ..jitter(north: -45, afterSeconds: 180)
        ..jitter()
        ..still(const Duration(minutes: 4))
        ..walk(300);
      final emitted = run(trace.fixes);
      expect(emitted, hasLength(1), reason: 'one check, stay not restarted');
      final event = emitted.single.event;
      expect(
        atStay.difference(event.arrivedAt).inSeconds,
        inInclusiveRange(0, 40),
        reason: 'the stay was not restarted by the jitter',
      );
      expect(event.stayMinutes, greaterThanOrEqualTo(11));
    });

    test('TC-17 one fix beyond 75 m is not a leave; two consecutive are', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 5))
        ..jitter(eastOffset: 90) // one far fix
        ..jitter(afterSeconds: 10) // back at the stay
        ..still(const Duration(minutes: 6))
        ..jitter(eastOffset: 90);
      expect(run(trace.fixes), isEmpty, reason: 'single far fixes only');
      trace.jitter(eastOffset: 100, afterSeconds: 8);
      final emitted = run(trace.fixes);
      expect(emitted, hasLength(1));
      expect(emitted.single.at, trace.fixes.last);
    });

    test('a fix between 40 m and 75 m breaks a run of far fixes', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 12))
        ..jitter(eastOffset: 90, afterSeconds: 8)
        ..jitter(eastOffset: 60, afterSeconds: 8)
        ..jitter(eastOffset: 90, afterSeconds: 8);
      expect(run(trace.fixes), isEmpty);
      trace.jitter(eastOffset: 95, afterSeconds: 8);
      expect(run(trace.fixes), hasLength(1));
    });

    test('inaccurate fixes are ignored, even when far away', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 12))
        ..seconds += 8
        ..fix(400, accuracy: 80)
        ..seconds += 8
        ..fix(410, accuracy: 120);
      expect(run(trace.fixes), isEmpty);
      trace.walk(300);
      expect(run(trace.fixes), hasLength(1));
    });

    test('two stays give two checks, each measured on its own', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 11))
        ..walk(400)
        ..still(const Duration(minutes: 14))
        ..walk(300);
      final emitted = run(trace.fixes);
      expect(emitted, hasLength(2));
      final [first, second] = [for (final e in emitted) e.event];
      expect(first.stayMinutes, inInclusiveRange(11, 12));
      expect(second.stayMinutes, inInclusiveRange(14, 15));
      expect(second.arrivedAt.isAfter(first.departedAt), isTrue);
      expect(distanceM(second.centre, at(600)), lessThan(10));
    });

    test('no second check for the same stay while walking on', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 12))
        ..walk(2000);
      expect(run(trace.fixes), hasLength(1));
    });

    test('the dwell threshold is configurable (FR-5.8)', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 4))
        ..walk(300);
      expect(run(trace.fixes), isEmpty);
      expect(run(trace.fixes, dwell: const Duration(minutes: 3)), hasLength(1));
    });

    test('a stay at the very first fix counts from that fix', () {
      final trace = Trace(t0)
        ..fix(0)
        ..still(const Duration(minutes: 15))
        ..walk(300);
      final emitted = run(trace.fixes);
      expect(emitted.single.event.arrivedAt, t0);
      expect(emitted.single.event.stayMinutes, 15);
    });

    for (final speed in [1, 10]) {
      test('TC-37 the demo trace names Cafe X and Shop Y (replay speed $speed; '
          'regression: on the emulator one jitter fix before a long silence '
          'dragged the centre to the Juice Bar)', () {
        final trace =
            jsonDecode(
                  File(
                    'assets/demo_traces/bazaar_walk.json',
                  ).readAsStringSync(),
                )
                as Map<String, Object?>;
        final fixes = [
          for (final raw in trace['points']! as List<Object?>)
            if (raw case final Map<String, Object?> p)
              PathPoint(
                lat: (p['lat']! as num).toDouble(),
                lng: (p['lng']! as num).toDouble(),
                t: t0.add(
                  Duration(
                    milliseconds: ((p['dt']! as num) * 1000 / speed).round(),
                  ),
                ),
                accuracy: (p['acc']! as num).toDouble(),
              ),
        ];
        final emitted = run(
          fixes,
          dwell: Duration(minutes: speed == 1 ? 10 : 1),
        );
        expect(emitted, hasLength(2));
        final names = [
          for (final e in emitted)
            stayPlaceName(demoPlaces, e.event.centre, e.event.stayMinutes),
        ];
        expect(names, ['Cafe X', 'Shop Y']);
      });
    }

    test('a stale fix (older than the previous one) is ignored', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 12));
      final stale = trace.fixes[trace.fixes.length - 3];
      trace
        ..fixes.add(
          PathPoint(
            lat: at(400).lat,
            lng: at(400).lng,
            t: stale.t,
            accuracy: 5,
          ),
        )
        ..walk(300);
      final emitted = run(trace.fixes);
      expect(emitted, hasLength(1));
      expect(emitted.single.event.stayMinutes, inInclusiveRange(11, 13));
      expect(distanceM(emitted.single.event.centre, at(200)), lessThan(10));
    });

    test('currentStay reports where and since when the user is staying', () {
      final detector = DepartureDetector(dwell: const Duration(minutes: 10));
      expect(detector.currentStay, isNull);
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 6))
        ..jitter(north: 5);
      trace.fixes.forEach(detector.onFix);
      final stay = detector.currentStay!;
      expect(distanceM(stay.centre, at(200)), lessThan(10));
      expect(stay.arrivedAt.isBefore(trace.now), isTrue);
    });
  });

  group('stayPlaceName (A6 step 4)', () {
    Place place(String title, double east) {
      final p = at(east);
      return Place(placeId: title, title: title, lat: p.lat, lng: p.lng);
    }

    test('names the stay after the nearest place within 50 m', () {
      final name = stayPlaceName(
        [place('Far Shop', 45), place('Cafe X', 12), place('Outside', 70)],
        at(0),
        14,
      );
      expect(name, 'Cafe X');
    });

    test('falls back to the stay length when nothing is within 50 m', () {
      expect(
        stayPlaceName([place('Outside', 70)], at(0), 14),
        'the place you stayed 14 min',
      );
      expect(stayPlaceName(const [], at(0), 1), 'the place you stayed 1 min');
    });
  });

  group('departureMessage (FR-5.2)', () {
    test('names the place and the stay length', () {
      expect(
        departureMessage('Cafe X', 14),
        'You just left Cafe X after 14 min. Still have everything?',
      );
    });

    test('without a place it says how long the stay was, once', () {
      expect(
        departureMessage(null, 14),
        'You just left the place you stayed 14 min. Still have everything?',
      );
    });
  });

  test('Place round-trips through the findPlacesAlong wire format', () {
    const place = Place(
      placeId: 'p1',
      title: 'Cafe X',
      address: 'Block A',
      lat: 28.6329,
      lng: 77.2196,
      phone: '+91 11 2345 6789',
      categories: ['Coffee Shop'],
    );
    expect(Place.fromJson(place.toJson()), place);
    final bare = Place.fromJson(const {
      'placeId': 'p2',
      'title': 'Shop Y',
      'lat': 1,
      'lng': 2,
      'phone': null,
    });
    expect(bare.phone, isNull);
    expect(bare.address, '');
    expect(bare.categories, isEmpty);
  });
}
