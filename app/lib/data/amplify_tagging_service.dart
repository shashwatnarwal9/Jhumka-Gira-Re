import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/amplify_api.dart';
import 'package:jhumka_gira_re/data/api_codec.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/ports/tagging_service.dart';

/// [TaggingService] over the `tagFitcheck` custom mutation.
class AmplifyTaggingService implements TaggingService {
  const AmplifyTaggingService();

  @override
  Future<Result<TaggingResult>> tagFitcheck({
    required String tripId,
    required String fitcheckPhotoKey,
    required List<String> itemPhotoKeys,
  }) async {
    try {
      final data = await runGraphQL(
        r'mutation T($tripId: ID!, $fitcheckPhotoKey: String!, '
        r'$itemPhotoKeys: [String]) { tagFitcheck(tripId: $tripId, '
        r'fitcheckPhotoKey: $fitcheckPhotoKey, '
        r'itemPhotoKeys: $itemPhotoKeys) }',
        variables: {
          'tripId': tripId,
          'fitcheckPhotoKey': fitcheckPhotoKey,
          'itemPhotoKeys': itemPhotoKeys,
        },
        mutation: true,
      );
      return Ok(parseTaggingResult(decodeOperationResult(data['tagFitcheck'])));
    } on AppError catch (e) {
      return Err(e);
    }
  }
}
