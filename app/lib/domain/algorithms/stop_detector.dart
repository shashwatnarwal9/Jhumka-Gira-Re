import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:meta/meta.dart';

/// A3: a place the user stopped at.
@immutable
class Stop with ValueEquality {
  const Stop({
    required this.centre,
    required this.arrivedAt,
    required this.departedAt,
  });

  final GeoPoint centre;
  final DateTime arrivedAt;
  final DateTime departedAt;

  Duration get duration => departedAt.difference(arrivedAt);

  @override
  List<Object?> get props => [centre, arrivedAt, departedAt];
}

/// A3: a cluster is the run of consecutive points within [radiusM] of its
/// first point; it is a stop when (time of the first point after it) − (time
/// of its first point) ≥ [minDuration]. A still phone sends no points under a
/// distance filter, so the wait shows as that gap. Not a stop → the next
/// point anchors a new try (stay-point detection, Li et al. 2008). One stray
/// point between two in-radius points is GPS jitter and is skipped. A cluster
/// that reaches the end of [path] lasts until [end] (e.g. now). The centre
/// is the dwell-weighted medoid, so walking points barely move it.
List<Stop> detectStops(
  List<PathPoint> path, {
  double radiusM = 50,
  Duration minDuration = const Duration(minutes: 3),
  DateTime? end,
}) {
  final stops = <Stop>[];
  var i = 0;
  while (i < path.length) {
    bool near(int k) => distanceM(path[i].geo, path[k].geo) <= radiusM;
    final members = [i];
    var j = i + 1;
    while (j < path.length) {
      if (near(j)) {
        members.add(j++);
      } else if (j + 1 < path.length && near(j + 1)) {
        j++; // ponytail: one stray fix is skipped; two in a row end the stop.
      } else {
        break;
      }
    }
    final departedAt = j < path.length ? path[j].t : (end ?? path[j - 1].t);
    if (departedAt.difference(path[i].t) < minDuration) {
      i++;
      continue;
    }
    DateTime next(int k) => k + 1 < path.length ? path[k + 1].t : departedAt;
    stops.add(
      Stop(
        centre: weightedMedoid(
          [for (final k in members) path[k]],
          [
            for (final k in members)
              next(k).difference(path[k].t).inMilliseconds / 1000,
          ],
        ),
        arrivedAt: path[i].t,
        departedAt: departedAt,
      ),
    );
    i = j;
  }
  return stops;
}
