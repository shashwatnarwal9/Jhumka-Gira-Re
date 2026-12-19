import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/algorithms/place_sampler.dart';

import '../../helpers/trace.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  group('A5 place sampling', () {
    test('a 460 m window gives samples every 100 m and its end', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(460);
      final samples = placeSamples(trace.fixes);
      expect(samples, hasLength(6));
      for (final (i, east) in [0, 100, 200, 300, 400].indexed) {
        expect(distanceM(samples[i], at(east.toDouble())), lessThan(1));
      }
      expect(distanceM(samples.last, at(460)), lessThan(1));
    });

    test('the end is skipped when it is within 50 m of the last sample', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(230);
      final samples = placeSamples(trace.fixes);
      expect(samples, hasLength(3), reason: '0, 100, 200; 230 is close');
    });

    test('stop centres come first and count toward the budget', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(300);
      final samples = placeSamples(trace.fixes, stops: [at(150, 90)]);
      expect(samples.first, at(150, 90));
      expect(samples, hasLength(5));
    });

    test('a long window is thinned evenly to 10 queries, ends included', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(3000);
      final samples = placeSamples(trace.fixes, stops: [at(1234, 200)]);
      expect(samples, hasLength(10));
      expect(samples.first, at(1234, 200));
      expect(distanceM(samples[1], at(0)), lessThan(1));
      expect(distanceM(samples.last, at(3000)), lessThan(1));
    });

    test('a sample within 40 m of an earlier one is dropped', () {
      final trace = Trace(t0)
        ..fix(0)
        ..walk(200);
      final samples = placeSamples(trace.fixes, stops: [at(110, 10)]);
      expect(samples.where((s) => distanceM(s, at(100)) < 1), isEmpty);
      expect(samples, hasLength(3), reason: 'stop, 0, 200');
    });

    test('a one-point window is one sample; nothing gives nothing', () {
      expect(placeSamples((Trace(t0)..fix(50)).fixes), [at(50)]);
      expect(placeSamples(const []), isEmpty);
      expect(placeSamples(const [], stops: [at(10)]), [at(10)]);
    });
  });
}
