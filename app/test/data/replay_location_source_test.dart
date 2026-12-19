import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/data/replay_location_source.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';

import '../helpers/fakes.dart';

void main() {
  final trace = jsonEncode({
    'points': [
      {'dt': 0, 'lat': 28.6315, 'lng': 77.2167, 'acc': 6},
      {'dt': 10, 'lat': 28.6316, 'lng': 77.2168, 'acc': 9},
      {'dt': 30, 'lat': 28.6317, 'lng': 77.2169, 'acc': 80},
    ],
  });

  test('FR-3.5 replays the trace in order with clock time and speed', () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 18, 10));
    final delays = <Duration>[];
    final source = ReplayLocationSource(
      loadTrace: () async => trace,
      clock: clock,
      speed: 10,
      delay: (d) async {
        delays.add(d);
        clock.advance(d);
      },
    );
    final fixes = await source.positions().toList();
    expect(delays, const [
      Duration.zero,
      Duration(seconds: 1),
      Duration(seconds: 2),
    ]);
    expect(fixes.map((f) => f.accuracy), [6, 9, 80]);
    expect(fixes.last.t, DateTime.utc(2026, 12, 18, 10, 0, 3));
    expect(fixes.first.lat, 28.6315);
  });

  test(
    'FR-9.3 current() is the trace start, then the last replayed fix',
    () async {
      final source = ReplayLocationSource(
        loadTrace: () async => trace,
        clock: FakeClock(DateTime.utc(2026)),
        delay: (_) async {},
      );
      expect(await source.current(), (lat: 28.6315, lng: 77.2167));
      await source.positions().toList();
      expect(await source.current(), (lat: 28.6317, lng: 77.2169));
    },
  );

  test('is always granted (no permission needed to replay)', () async {
    final source = ReplayLocationSource(
      loadTrace: () async => trace,
      clock: FakeClock(DateTime.utc(2026)),
    );
    expect(await source.check(), LocationAccess.granted);
    expect(await source.request(), LocationAccess.granted);
  });

  test('a malformed trace fails the stream instead of emitting junk', () {
    final source = ReplayLocationSource(
      loadTrace: () async => '{"points": [{"dt": 0}]}',
      clock: FakeClock(DateTime.utc(2026)),
      delay: (_) async {},
    );
    expect(source.positions().toList(), throwsFormatException);
  });
}
