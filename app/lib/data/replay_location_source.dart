import 'dart:convert';

import 'package:jhumka_gira_re/core/clock.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';

/// Replays a recorded trace instead of GPS (FR-3.5, ADR-0006). Trace format:
/// `{"points": [{"dt": seconds since start, "lat", "lng", "acc"}]}`. Fixes
/// carry the wall-clock time of emission; delays are divided by the speed.
class ReplayLocationSource implements LocationSource {
  ReplayLocationSource({
    required Future<String> Function() loadTrace,
    required Clock clock,
    int speed = 1,
    Future<void> Function(Duration) delay = Future<void>.delayed,
  }) : _loadTrace = loadTrace,
       _clock = clock,
       _speed = speed < 1 ? 1 : speed,
       _delay = delay;

  final Future<String> Function() _loadTrace;
  final Clock _clock;
  final int _speed;
  final Future<void> Function(Duration) _delay;
  GeoPoint? _last;

  @override
  Future<LocationAccess> check() async => LocationAccess.granted;

  @override
  Future<LocationAccess> request() async => LocationAccess.granted;

  @override
  Future<void> openSettings() async {}

  /// The last replayed fix, or the trace's start before the replay.
  @override
  Future<GeoPoint?> current() async {
    if (_last case final last?) return last;
    final trace = jsonDecode(await _loadTrace()) as Json;
    final first = (trace['points']! as List<Object?>).first! as Json;
    return (lat: first.number('lat'), lng: first.number('lng'));
  }

  @override
  Stream<PathPoint> positions() async* {
    final trace = jsonDecode(await _loadTrace()) as Json;
    var previous = 0.0;
    for (final raw in trace['points']! as List<Object?>) {
      final p = raw! as Json;
      final dt = p.number('dt');
      await _delay(
        Duration(milliseconds: ((dt - previous) * 1000 / _speed).round()),
      );
      previous = dt;
      _last = (lat: p.number('lat'), lng: p.number('lng'));
      yield PathPoint(
        lat: p.number('lat'),
        lng: p.number('lng'),
        t: _clock.now(),
        accuracy: p.number('acc'),
      );
    }
  }
}
