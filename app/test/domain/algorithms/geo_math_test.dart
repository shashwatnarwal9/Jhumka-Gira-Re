import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  PathPoint p(double lat, double lng, {double acc = 5, int s = 0}) => PathPoint(
    lat: lat,
    lng: lng,
    t: t0.add(Duration(seconds: s)),
    accuracy: acc,
  );

  group('distanceM (haversine)', () {
    test('one degree of latitude is about 111.2 km', () {
      expect(
        distanceM((lat: 0, lng: 0), (lat: 1, lng: 0)),
        closeTo(111195, 1),
      );
    });

    test('0.001 degree of latitude in Delhi is about 111 m', () {
      expect(
        distanceM((lat: 28.632, lng: 77.219), (lat: 28.633, lng: 77.219)),
        closeTo(111.2, 0.5),
      );
    });

    test('longitude degrees shrink with latitude (cos 60 = 0.5)', () {
      expect(
        distanceM((lat: 60, lng: 0), (lat: 60, lng: 1)),
        closeTo(55597, 5),
      );
    });

    test('is zero for the same point and symmetric', () {
      const a = (lat: 28.6, lng: 77.2);
      const b = (lat: 28.7, lng: 77.3);
      expect(distanceM(a, a), 0);
      expect(distanceM(a, b), closeTo(distanceM(b, a), 1e-9));
    });
  });

  group('pathLengthM', () {
    test('sums consecutive segments', () {
      final path = [p(0, 0), p(0.001, 0, s: 10), p(0.002, 0, s: 20)];
      expect(pathLengthM(path), closeTo(222.4, 0.5));
    });

    test('is zero for empty and single-point paths', () {
      expect(pathLengthM(const []), 0);
      expect(pathLengthM([p(1, 1)]), 0);
    });
  });

  group('isUsableFix (FR-3.3)', () {
    test('TC-03 discards a fix with 80 m accuracy', () {
      expect(isUsableFix(p(28.6, 77.2, acc: 80)), isFalse);
    });

    test('keeps fixes at or better than 50 m', () {
      expect(isUsableFix(p(28.6, 77.2, acc: 50)), isTrue);
      expect(isUsableFix(p(28.6, 77.2, acc: 3)), isTrue);
    });

    test('discards a fix with an impossible negative or NaN accuracy', () {
      expect(isUsableFix(p(28.6, 77.2, acc: -1)), isFalse);
      expect(isUsableFix(p(28.6, 77.2, acc: double.nan)), isFalse);
    });
  });
}
