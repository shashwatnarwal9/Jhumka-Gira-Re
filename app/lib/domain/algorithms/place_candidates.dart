import 'dart:math' as math;

import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/algorithms/stop_detector.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';

/// Shown for a stop with no listed place near it.
const unlistedStopTitle = 'Unlisted place where you stopped';

/// FR-7.1 and A4 (FR-8.1): [places] found along a lost window, plus each of
/// its [stops] with no place within [stopMatchM], ranked by
/// score = Σ dtᵢ · exp(−dᵢ / [lambdaM]) over the window points, where dtᵢ is
/// a point's time to the next one capped at [maxGap] (the last point counts
/// up to [end]) and dᵢ its distance to the candidate. estimate = score /
/// Σ score. Each candidate also carries its distance from the path and the
/// time spent within [nearM] of it. Deduped by placeId (TC-15); candidates
/// more than [dropM] from every point are dropped.
List<PlaceCandidate> candidatesAlong(
  List<Place> places,
  List<PathPoint> window, {
  required DateTime end,
  List<Stop> stops = const [],
  double lambdaM = 40,
  double nearM = 80,
  double dropM = 150,
  double stopMatchM = 60,
  Duration maxGap = const Duration(minutes: 30),
}) {
  if (window.isEmpty) return const [];
  final unique = <String, Place>{};
  for (final p in places) {
    unique.putIfAbsent(p.placeId, () => p);
  }
  for (final s in stops) {
    if (unique.values.every((p) => distanceM(p.geo, s.centre) > stopMatchM)) {
      final id = 'stop:${s.arrivedAt.toUtc().toIso8601String()}';
      unique[id] = Place(
        placeId: id,
        title: unlistedStopTitle,
        lat: s.centre.lat,
        lng: s.centre.lng,
      );
    }
  }
  final dts = [
    for (var i = 0; i < window.length; i++)
      _clamp(
        (i + 1 < window.length ? window[i + 1].t : end).difference(
          window[i].t,
        ),
        maxGap,
      ),
  ];
  final scored = <(Place, double, Duration, double)>[];
  for (final place in unique.values) {
    var nearest = double.infinity;
    var nearby = Duration.zero;
    var score = 0.0;
    for (var i = 0; i < window.length; i++) {
      final d = distanceM(place.geo, window[i].geo);
      nearest = math.min(nearest, d);
      score += dts[i].inMilliseconds / 1000 * math.exp(-d / lambdaM);
      if (d <= nearM) nearby += dts[i];
    }
    if (nearest <= dropM) scored.add((place, nearest, nearby, score));
  }
  final total = scored.fold<double>(0, (sum, c) => sum + c.$4);
  return [
    for (final (place, nearest, nearby, score) in scored)
      PlaceCandidate(
        place: place,
        distanceM: nearest,
        nearby: nearby,
        estimate: total > 0 ? score / total : 0,
      ),
  ]..sort((a, b) {
    final byScore = b.estimate.compareTo(a.estimate);
    return byScore != 0 ? byScore : a.distanceM.compareTo(b.distanceM);
  });
}

Duration _clamp(Duration dt, Duration max) =>
    dt.isNegative ? Duration.zero : (dt > max ? max : dt);
