import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';

/// A5: where to search for places along a lost window. [stops] first, then
/// the window's polyline every [stepM] (its start, every step, and its end
/// when that is more than half a step from the last sample), thinned evenly
/// to [maxSamples]. A sample within [mergeM] of an earlier one is dropped.
// ponytail: 10 searches of 80 m leave gaps on windows longer than ~1.6 km;
// widen the radius or allow more queries if long windows turn out common.
List<GeoPoint> placeSamples(
  List<PathPoint> window, {
  List<GeoPoint> stops = const [],
  double stepM = 100,
  int maxSamples = 10,
  double mergeM = 40,
}) {
  final samples = <GeoPoint>[];
  void add(GeoPoint p) {
    if (samples.length < maxSamples &&
        samples.every((s) => distanceM(s, p) > mergeM)) {
      samples.add(p);
    }
  }

  stops.forEach(add);
  final along = _resample(window, stepM);
  final budget = maxSamples - samples.length;
  if (along.length <= budget) {
    along.forEach(add);
  } else if (budget > 0) {
    final last = along.length - 1;
    for (var i = 0; i < budget; i++) {
      add(along[(i * last / (budget > 1 ? budget - 1 : 1)).round()]);
    }
  }
  return samples;
}

List<GeoPoint> _resample(List<PathPoint> path, double stepM) {
  if (path.isEmpty) return const [];
  final out = [path.first.geo];
  var walked = 0.0; // since the last sample
  for (var i = 1; i < path.length; i++) {
    final a = path[i - 1].geo;
    final b = path[i].geo;
    final segment = distanceM(a, b);
    if (segment == 0) continue;
    var next = stepM - walked; // where the next sample falls on this segment
    while (next <= segment) {
      final f = next / segment;
      out.add((
        lat: a.lat + (b.lat - a.lat) * f,
        lng: a.lng + (b.lng - a.lng) * f,
      ));
      next += stepM;
    }
    walked = segment - (next - stepM);
  }
  if (distanceM(out.last, path.last.geo) > stepM / 2) out.add(path.last.geo);
  return out;
}
