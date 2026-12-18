import 'dart:convert';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';

/// Decodes a custom operation's AWSJSON result, which may arrive as a JSON
/// string or as an object, and turns an `{error: {code, message}}` envelope
/// into an [AppError] (docs/API.md, contracts/fixtures).
Json decodeOperationResult(Object? value) {
  final decoded = value is String ? jsonDecode(value) : value;
  if (decoded is! Map<String, Object?>) {
    throw const AppError(ErrorCode.validationError, 'unexpected result');
  }
  if (decoded['error'] case final Map<String, Object?> error) {
    throw AppError(
      ErrorCode.fromWire(error['code'] as String?) ?? ErrorCode.networkOffline,
      error['message'] as String? ?? '',
    );
  }
  return decoded;
}

PushResult parsePushResult(Json json) => (
  accepted: json.number('accepted').round(),
  rejected: [
    for (final r in json['rejected'] as List<Object?>? ?? const [])
      (
        index: (r! as Json).number('index').round(),
        code: (r as Json).str('code'),
      ),
  ],
);

List<PathPoint> parsePath(Json json) => [
  for (final p in json['points'] as List<Object?>? ?? const [])
    PathPoint.fromJson(p! as Json),
];
