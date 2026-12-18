import 'dart:convert';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/amplify_api.dart';
import 'package:jhumka_gira_re/data/api_codec.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';

/// [PlaceSearch] over the `findPlacesAlong` custom query.
class AmplifyPlaceSearch implements PlaceSearch {
  const AmplifyPlaceSearch();

  @override
  Future<Result<List<Place>>> findPlacesAlong({
    required String tripId,
    required List<GeoPoint> samplePoints,
    int? radiusM,
  }) async {
    try {
      final data = await runGraphQL(
        r'query F($tripId: ID!, $samplePoints: AWSJSON!, $radiusM: Int) '
        r'{ findPlacesAlong(tripId: $tripId, samplePoints: $samplePoints, '
        r'radiusM: $radiusM) }',
        variables: {
          'tripId': tripId,
          'samplePoints': jsonEncode([
            for (final p in samplePoints) {'lat': p.lat, 'lng': p.lng},
          ]),
          'radiusM': radiusM,
        },
      );
      return Ok(parsePlaces(decodeOperationResult(data['findPlacesAlong'])));
    } on AppError catch (e) {
      return Err(e);
    }
  }
}
