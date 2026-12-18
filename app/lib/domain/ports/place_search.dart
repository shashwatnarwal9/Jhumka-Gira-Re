import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';

/// Nearby places (Amazon Location Places via `findPlacesAlong`).
// ignore: one_member_abstracts, a port with one operation is the point here.
abstract interface class PlaceSearch {
  /// Places near any of [samplePoints] (at most 10), deduped; Err with
  /// PLACES_UNAVAILABLE / NETWORK_OFFLINE when the search cannot run.
  Future<Result<List<Place>>> findPlacesAlong({
    required String tripId,
    required List<GeoPoint> samplePoints,
    int? radiusM,
  });
}
