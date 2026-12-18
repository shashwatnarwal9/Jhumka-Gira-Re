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

double _rad(double degrees) => degrees * math.pi / 180;
