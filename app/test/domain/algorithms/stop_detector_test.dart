import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/algorithms/stop_detector.dart';

import '../../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  group('A3 stop detection', () {
    test('TC-13 a trace with stops of 12 and 25 min gives two stops', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(300)
        ..still(const Duration(minutes: 12))
        ..walk(400)
        ..still(const Duration(minutes: 25))
        ..walk(300);
      final stops = detectStops(trace.fixes);
      expect(stops, hasLength(2));
      expect(distanceM(stops[0].centre, at(300)), lessThan(30));
      expect(distanceM(stops[1].centre, at(700)), lessThan(30));
      expect(stops[0].duration.inMinutes, inInclusiveRange(12, 13));
      expect(stops[1].duration.inMinutes, inInclusiveRange(25, 26));
      expect(stops[1].arrivedAt.isAfter(stops[0].departedAt), isTrue);
    });

    test('a single jitter fix during a stop does not split it in two', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(300)
        ..still(const Duration(minutes: 5))
        ..jitter(north: 60, afterSeconds: 0)
        ..jitter(afterSeconds: 120)
        ..still(const Duration(minutes: 7))
        ..walk(300);
      final stops = detectStops(trace.fixes);
      expect(stops, hasLength(1));
      expect(stops.single.duration.inMinutes, inInclusiveRange(14, 15));
    });

    test('walking never makes a stop', () {
      final trace = Trace(t0)..fix(0);
      for (var i = 0; i < 100; i++) {
        trace.walk(10);
      }
      expect(detectStops(trace.fixes), isEmpty);
    });

    test('a pause shorter than 3 min is not a stop', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200)
        ..still(const Duration(minutes: 2))
        ..walk(200);
      expect(detectStops(trace.fixes), isEmpty);
    });

    test('a stop still in progress at the end counts up to the given end', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200);
      final end = trace.now.add(const Duration(minutes: 9));
      expect(detectStops(trace.fixes), isEmpty, reason: 'no end given');
      final stops = detectStops(trace.fixes, end: end);
      expect(stops, hasLength(1));
      expect(stops.single.departedAt, end);
    });

    test('an empty or single-point path has no stops', () {
      expect(detectStops(const []), isEmpty);
      expect(detectStops((Trace(t0)..fix(0)).fixes), isEmpty);
    });
  });
}
