import 'dart:math' as math;

import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';

const GeoPoint origin = (lat: 28.6315, lng: 77.2167);

/// A point [east] / [north] metres from [origin].
GeoPoint at(double east, [double north = 0]) => (
  lat: origin.lat + north / 111195,
  lng: origin.lng + east / (111195 * math.cos(origin.lat * math.pi / 180)),
);

/// Builds a fix stream like geolocator with a 10 m distance filter: one fix
/// per 10 m walked (8 s apart), none while the phone is still.
class Trace {
  Trace(this.t0);

  final DateTime t0;
  final fixes = <PathPoint>[];
  int seconds = 0;
  double east = 0;

  DateTime get now => t0.add(Duration(seconds: seconds));

  void fix(double east, {double north = 0, double accuracy = 8}) {
    final p = at(east, north);
    fixes.add(PathPoint(lat: p.lat, lng: p.lng, t: now, accuracy: accuracy));
  }

  void walk(double metres) {
    for (var walked = 10.0; walked <= metres; walked += 10) {
      seconds += 8;
      east += 10;
      fix(east);
    }
  }

  /// Stationary: no fixes for [d].
  void still(Duration d) => seconds += d.inSeconds;

  /// A GPS jump while still: one fix [north]/[eastOffset] metres away.
  void jitter({
    double north = 0,
    double eastOffset = 0,
    int afterSeconds = 60,
  }) {
    seconds += afterSeconds;
    fix(east + eastOffset, north: north);
  }
}
