import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';

void main() {
  final t = DateTime.utc(2026, 12, 18, 10, 40);

  test('round-trips through the wire format used by pushPositions', () {
    final p = PathPoint(lat: 28.63275, lng: 77.21945, t: t, accuracy: 8);
    final json = p.toJson();
    expect(json, {
      'lat': 28.63275,
      'lng': 77.21945,
      't': '2026-12-18T10:40:00.000Z',
      'accuracy': 8.0,
    });
    expect(PathPoint.fromJson(json), p);
  });

  test('server points without accuracy decode with accuracy 0', () {
    final p = PathPoint.fromJson(const {
      'lat': 1,
      'lng': 2,
      't': '2026-12-18T10:40:00.000Z',
      'accuracy': null,
    });
    expect(p.accuracy, 0);
    expect(p.lat, 1.0);
  });

  test('rejects a point without a timestamp', () {
    expect(
      () => PathPoint.fromJson(const {'lat': 1, 'lng': 2}),
      throwsFormatException,
    );
  });
}
