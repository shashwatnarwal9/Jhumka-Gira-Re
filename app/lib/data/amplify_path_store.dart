import 'dart:convert';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/amplify_api.dart';
import 'package:jhumka_gira_re/data/api_codec.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';

/// [PathStore] over the `pushPositions` / `getTripPath` / `deleteTripData`
/// custom operations.
class AmplifyPathStore implements PathStore {
  const AmplifyPathStore();

  @override
  Future<Result<PushResult>> pushPositions(
    String tripId,
    List<PathPoint> points,
  ) => _guard(() async {
    final data = await runGraphQL(
      r'mutation P($tripId: ID!, $points: AWSJSON!) '
      r'{ pushPositions(tripId: $tripId, points: $points) }',
      variables: {
        'tripId': tripId,
        'points': jsonEncode([for (final p in points) p.toJson()]),
      },
      mutation: true,
    );
    return parsePushResult(decodeOperationResult(data['pushPositions']));
  });

  @override
  Future<Result<List<PathPoint>>> tripPath(
    String tripId, {
    DateTime? from,
    DateTime? to,
  }) => _guard(() async {
    final data = await runGraphQL(
      r'query G($tripId: ID!, $from: AWSDateTime, $to: AWSDateTime) '
      r'{ getTripPath(tripId: $tripId, from: $from, to: $to) }',
      variables: {
        'tripId': tripId,
        'from': from == null ? null : isoUtc(from),
        'to': to == null ? null : isoUtc(to),
      },
    );
    return parsePath(decodeOperationResult(data['getTripPath']));
  });

  @override
  Future<Result<void>> deleteTripData(String tripId) => _guard(() async {
    final data = await runGraphQL(
      r'mutation D($tripId: ID!) { deleteTripData(tripId: $tripId) }',
      variables: {'tripId': tripId},
      mutation: true,
    );
    decodeOperationResult(data['deleteTripData']);
  });

  static Future<Result<T>> _guard<T>(Future<T> Function() body) async {
    try {
      return Ok(await body());
    } on AppError catch (e) {
      return Err(e);
    }
  }
}
