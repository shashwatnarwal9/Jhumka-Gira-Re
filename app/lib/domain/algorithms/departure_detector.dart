import 'dart:math' as math;

import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:meta/meta.dart';

/// A6: the user left a stay that lasted at least the dwell threshold.
@immutable
class DepartureEvent with ValueEquality {
  const DepartureEvent({
    required this.centre,
    required this.arrivedAt,
    required this.departedAt,
  });

  final GeoPoint centre;
  final DateTime arrivedAt;
  final DateTime departedAt;

  int get stayMinutes => departedAt.difference(arrivedAt).inMinutes;

  @override
  List<Object?> get props => [centre, arrivedAt, departedAt];
}

typedef StayStatus = ({GeoPoint centre, DateTime arrivedAt});

/// A6 stay and leave detection, driven by incoming fixes (no polling).
///
/// - A stay is the fixes within [stayRadiusM] of its centre. Each fix counts
///   for the time until the next fix: with a 10 m distance filter a still
///   phone only reports when GPS drifts, so the reported spot gets the weight
///   of the wait. The centre is the dwell-weighted **medoid** (the stay fix
///   with the least weighted distance to all others), not the mean: a single
///   drifted fix followed by a long silence would drag a mean far off (seen
///   on the emulator with the demo trace).
/// - A leave is confirmed by 2 consecutive accurate fixes more than
///   [leaveDistanceM] from the centre; a fix in between (radius .. leave
///   distance) breaks the run, so GPS jitter cannot fake a leave.
/// - The stay lasted from its first fix within the radius of the final centre
///   (`arrivedAt`) to the first fix of the final run outside it
///   (`departedAt`, as A3's "first point after the cluster"). It qualifies
///   when that is at least [dwell]. One event per stay.
/// - The next stay starts at the first fix of that outside run, and the run is
///   replayed into it: a stop made just after leaving the previous stay (for
///   example 50 m on from where a walking stay was anchored) is not lost
///   while the old stay's leave is still unconfirmed.
class DepartureDetector {
  DepartureDetector({
    required this.dwell,
    this.leaveDistanceM = 75,
    this.stayRadiusM = 40,
    this.maxAccuracyM = maxFixAccuracyM,
  });

  final Duration dwell;
  final double leaveDistanceM;
  final double stayRadiusM;
  final double maxAccuracyM;

  final _fixes = <PathPoint>[];
  final _weights = <double>[];
  PathPoint? _previous;
  var _previousInside = false;
  final _outsideRun = <PathPoint>[];
  var _farInARow = 0;

  /// Where and since when the user is staying (for the "here for N min"
  /// display); null before the first fix. While the user is outside the
  /// current stay, it is the stay that run would become.
  StayStatus? get currentStay {
    if (_fixes.isEmpty) return null;
    if (_outsideRun.isNotEmpty) {
      final provisional = DepartureDetector(
        dwell: dwell,
        leaveDistanceM: leaveDistanceM,
        stayRadiusM: stayRadiusM,
        maxAccuracyM: maxAccuracyM,
      );
      _outsideRun.forEach(provisional._step);
      return provisional.currentStay;
    }
    final centre = _centre;
    return (centre: centre, arrivedAt: _arrivedAt(centre));
  }

  DepartureEvent? onFix(PathPoint fix) =>
      isUsableFix(fix, maxAccuracyM: maxAccuracyM) ? _step(fix) : null;

  DepartureEvent? _step(PathPoint fix) {
    final previous = _previous;
    if (previous == null) {
      _startAt(fix);
      return null;
    }
    // A stale fix (Android may deliver an older cached one) would credit
    // negative dwell time and lose the stay's weight.
    if (fix.t.isBefore(previous.t)) return null;
    // The time since the previous fix was spent there, if it was in the stay.
    if (_previousInside) {
      _weights.last += fix.t.difference(previous.t).inMilliseconds / 1000;
    }
    _previous = fix;
    final distance = distanceM(_centre, fix.geo);
    if (distance <= stayRadiusM) {
      _fixes.add(fix);
      _weights.add(0);
      _previousInside = true;
      _outsideRun.clear(); // back in the stay: that was jitter
      _farInARow = 0;
      return null;
    }
    _previousInside = false;
    _outsideRun.add(fix);
    if (distance <= leaveDistanceM) {
      _farInARow = 0;
      return null;
    }
    if (++_farInARow < 2) return null;

    // Leave confirmed.
    final centre = _centre;
    final arrivedAt = _arrivedAt(centre);
    final departedAt = _outsideRun.first.t;
    final event = departedAt.difference(arrivedAt) < dwell
        ? null
        : DepartureEvent(
            centre: centre,
            arrivedAt: arrivedAt,
            departedAt: departedAt,
          );
    final run = [..._outsideRun];
    _startAt(run.first);
    // A run ends at its first confirmation, so replaying it cannot leave the
    // new stay again in practice; an event there would still be reported.
    DepartureEvent? replayed;
    for (final f in run.skip(1)) {
      replayed ??= _step(f);
    }
    return event ?? replayed;
  }

  void _startAt(PathPoint fix) {
    _fixes
      ..clear()
      ..add(fix);
    _weights
      ..clear()
      ..add(0);
    _previous = fix;
    _previousInside = true;
    _outsideRun.clear();
    _farInARow = 0;
  }

  GeoPoint get _centre {
    if (_weights.every((w) => w == 0)) {
      // Before any time has passed every fix counts the same.
      var lat = 0.0;
      var lng = 0.0;
      for (final f in _fixes) {
        lat += f.lat;
        lng += f.lng;
      }
      return (lat: lat / _fixes.length, lng: lng / _fixes.length);
    }
    // ponytail: O(n²) in the stay's fixes (tens with a 10 m filter); switch
    // to a Weiszfeld geometric median if stays ever hold thousands.
    final metresPerDegLng =
        _metresPerDegLat * math.cos(_fixes.first.lat * math.pi / 180);
    double distance(PathPoint a, PathPoint b) {
      final dy = (a.lat - b.lat) * _metresPerDegLat;
      final dx = (a.lng - b.lng) * metresPerDegLng;
      return math.sqrt(dx * dx + dy * dy);
    }

    var best = _fixes.first;
    var bestCost = double.infinity;
    for (final candidate in _fixes) {
      var cost = 0.0;
      for (var i = 0; i < _fixes.length && cost < bestCost; i++) {
        cost += _weights[i] * distance(candidate, _fixes[i]);
      }
      if (cost < bestCost) {
        bestCost = cost;
        best = candidate;
      }
    }
    return best.geo;
  }

  static const double _metresPerDegLat = earthRadiusM * math.pi / 180;

  DateTime _arrivedAt(GeoPoint centre) => _fixes
      .firstWhere(
        (f) => distanceM(centre, f.geo) <= stayRadiusM,
        orElse: () => _fixes.first,
      )
      .t;
}

/// A6 step 4: the place nearest to [centre] within [withinM], if any.
Place? nearestPlace(
  List<Place> places,
  GeoPoint centre, {
  double withinM = 50,
}) {
  Place? nearest;
  var best = withinM;
  for (final place in places) {
    final d = distanceM(centre, place.geo);
    if (d <= best) {
      best = d;
      nearest = place;
    }
  }
  return nearest;
}

/// A6 step 4: the stay is named after the nearest place within [withinM] of
/// its centre, else by its length ("the place you stayed 14 min").
String stayPlaceName(
  List<Place> places,
  GeoPoint centre,
  int stayMinutes, {
  double withinM = 50,
}) =>
    nearestPlace(places, centre, withinM: withinM)?.title ??
    'the place you stayed $stayMinutes min';

/// FR-5.2: the departure notification text.
String departureMessage(String? placeTitle, int stayMinutes) =>
    placeTitle == null
    ? 'You just left the place you stayed $stayMinutes min. '
          'Still have everything?'
    : 'You just left $placeTitle after $stayMinutes min. '
          'Still have everything?';
