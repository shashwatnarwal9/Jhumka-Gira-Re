import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';

/// AI tagging of the start fitcheck (one call per trip, BR-3).
// ignore: one_member_abstracts, a port with one operation is the point here.
abstract interface class TaggingService {
  Future<Result<TaggingResult>> tagFitcheck({
    required String tripId,
    required String fitcheckPhotoKey,
    required List<String> itemPhotoKeys,
  });
}
