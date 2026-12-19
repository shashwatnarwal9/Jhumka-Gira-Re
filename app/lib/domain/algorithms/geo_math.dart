import 'dart:math' as math;

import 'package:jhumka_gira_re/domain/entities/path_point.dart';

typedef GeoPoint = ({double lat, double lng});

/// Mean Earth radius (IUGG), metres.
const earthRadiusM = 6371008.8;

/// Fixes less accurate than this are discarded (FR-3.3).
const maxFixAccuracyM = 50.0;

/// Great-circle distance in metres (haversine).
double distanceM(GeoPoint a, GeoPoint b) {
  final dLat = _rad(b.lat - a.lat);
  final dLng = _rad(b.lng - a.lng);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(a.lat)) *
          math.cos(_rad(b.lat)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadiusM * math.asin(math.min(1, math.sqrt(h)));
}

/// Sum of consecutive segment lengths, metres.
double pathLengthM(List<PathPoint> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += distanceM(points[i - 1].geo, points[i].geo);
  }
  return total;
}

/// FR-3.3: only fixes with a known accuracy of at most [maxAccuracyM] count.
bool isUsableFix(PathPoint fix, {double maxAccuracyM = maxFixAccuracyM}) =>
    fix.accuracy >= 0 && fix.accuracy <= maxAccuracyM;

/// The point of [points] with the least [weights]-weighted distance to all
/// of them (a weighted medoid). Unlike a weighted mean, one stray fix before
/// a long silence cannot drag it off the place where the time was spent.
// ponytail: O(n²) in the points (tens with a 10 m filter); switch to a
// Weiszfeld geometric median if clusters ever hold thousands.
GeoPoint weightedMedoid(List<PathPoint> points, List<double> weights) {
  final metresPerDegLng = _metresPerDegLat * math.cos(_rad(points.first.lat));
  double distance(PathPoint a, PathPoint b) {
    final dy = (a.lat - b.lat) * _metresPerDegLat;
    final dx = (a.lng - b.lng) * metresPerDegLng;
    return math.sqrt(dx * dx + dy * dy);
  }

  var best = points.first;
  var bestCost = double.infinity;
  for (final candidate in points) {
    var cost = 0.0;
    for (var i = 0; i < points.length && cost < bestCost; i++) {
      cost += weights[i] * distance(candidate, points[i]);
    }
    if (cost < bestCost) {
      bestCost = cost;
      best = candidate;
    }
  }
  return best.geo;
}

const double _metresPerDegLat = earthRadiusM * math.pi / 180;

double _rad(double degrees) => degrees * math.pi / 180;
