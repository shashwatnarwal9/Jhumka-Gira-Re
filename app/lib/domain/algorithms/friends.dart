import 'dart:math' as math;

import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';

/// FR-9.3: a friend's position is shown for this long after it was sent.
const presenceMaxAge = Duration(hours: 24);

/// FR-9.5: the most path points and places a shared search carries (the
/// social Lambda refuses more).
const maxSharedPathPoints = 300;
const maxSharedPlaces = 5;

/// BR-11: the precision a position leaves the phone with, 3 decimals (about
/// 110 m). The server rounds again.
GeoPoint coarsen(GeoPoint p) => (lat: _round3(p.lat), lng: _round3(p.lng));

double _round3(double x) => (x * 1000).round() / 1000;

/// A position from the last 24 h (one stamped ahead of this phone's clock
/// counts as now).
bool isFresh(FriendLocation? location, DateTime now) =>
    location != null && now.difference(location.at) <= presenceMaxAge;

/// FR-9.4: accepted friends with a position from the last 24 h.
List<Friend> friendsOnMap(List<Friend> friends, DateTime now) => [
  for (final f in friends)
    if (f.state == FriendState.friends && isFresh(f.location, now)) f,
];

/// FR-9.5: accepted friends to ask, those with a fresh position nearest to
/// [target] first, then everyone else by name.
List<Friend> friendsByDistance(
  List<Friend> friends,
  GeoPoint? target,
  DateTime now,
) {
  double? away(Friend f) => target != null && isFresh(f.location, now)
      ? distanceM(f.location!.geo, target)
      : null;
  final accepted =
      [
        for (final f in friends)
          if (f.state == FriendState.friends) (friend: f, distance: away(f)),
      ]..sort((a, b) {
        final (x, y) = (a.distance, b.distance);
        if (x != null && y != null && x != y) return x.compareTo(y);
        if ((x == null) != (y == null)) return x == null ? 1 : -1;
        return a.friend.name.toLowerCase().compareTo(
          b.friend.name.toLowerCase(),
        );
      });
  return [for (final a in accepted) a.friend];
}

/// FR-9.5: the window's path thinned to [maxSharedPathPoints] (ends kept)
/// and its [maxSharedPlaces] most likely places, text clipped to the
/// server's limits so a long name never blocks asking for help.
ShareSnapshot buildShareSnapshot({
  required String itemName,
  required DateTime windowStart,
  required DateTime windowEnd,
  required List<GeoPoint> path,
  required List<PlaceCandidate> places,
}) {
  final top = [...places]..sort((a, b) => b.estimate.compareTo(a.estimate));
  return ShareSnapshot(
    itemName: _clip(itemName, 80),
    windowStart: windowStart,
    windowEnd: windowEnd,
    path: _thin(path, maxSharedPathPoints),
    places: [for (final c in top.take(maxSharedPlaces)) _fit(c)],
  );
}

List<T> _thin<T>(List<T> points, int max) {
  if (points.length <= max) return points;
  final step = (points.length - 1) / (max - 1);
  return [for (var i = 0; i < max; i++) points[(i * step).round()]];
}

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

PlaceCandidate _fit(PlaceCandidate c) {
  final p = c.place;
  final phone = p.phone;
  return PlaceCandidate(
    place: Place(
      placeId: p.placeId,
      title: _clip(p.title, 120),
      address: _clip(p.address, 200),
      lat: p.lat,
      lng: p.lng,
      phone: phone != null && phone.length <= 40 ? phone : null,
    ),
    distanceM: c.distanceM,
    nearby: c.nearby,
    estimate: math.min(1, math.max(0, c.estimate)),
  );
}

/// FR-9.1: a friend code as typed (any case, spaces, dashes) in its stored
/// form, or null when it cannot be one: 6 of the letters and digits codes
/// use (no 0, O, 1 or I).
String? normaliseFriendCode(String input) {
  final code = input.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  return RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(code) ? code : null;
}
