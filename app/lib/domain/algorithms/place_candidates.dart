import 'dart:math' as math;

import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';

/// FR-7.1 and the interim FR-8.1 order: [places] found along a lost window,
/// each with its distance from the window's points and the time spent within
/// [nearM] of it (every point's time to the next one, capped at [maxGap]; the
/// last point counts up to [end]). Deduped by placeId (TC-15); places more
/// than [dropM] from every point are dropped; ordered by time nearby, then
/// distance. A4 (M7) replaces this order with scores.
List<PlaceCandidate> candidatesAlong(
  List<Place> places,
  List<PathPoint> window, {
  required DateTime end,
  double nearM = 80,
  double dropM = 150,
  Duration maxGap = const Duration(minutes: 30),
}) {
  if (window.isEmpty) return const [];
  final unique = <String, Place>{};
  for (final p in places) {
    unique.putIfAbsent(p.placeId, () => p);
  }
  final candidates = <PlaceCandidate>[];
  for (final place in unique.values) {
    var nearest = double.infinity;
    var nearby = Duration.zero;
    for (var i = 0; i < window.length; i++) {
      final d = distanceM(place.geo, window[i].geo);
      nearest = math.min(nearest, d);
      if (d > nearM) continue;
      final next = i + 1 < window.length ? window[i + 1].t : end;
      final dt = next.difference(window[i].t);
      nearby += dt.isNegative ? Duration.zero : (dt > maxGap ? maxGap : dt);
    }
    if (nearest <= dropM) {
      candidates.add(
        PlaceCandidate(place: place, distanceM: nearest, nearby: nearby),
      );
    }
  }
  return candidates..sort((a, b) {
    final byTime = b.nearby.compareTo(a.nearby);
    return byTime != 0 ? byTime : a.distanceM.compareTo(b.distanceM);
  });
}
