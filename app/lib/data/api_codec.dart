import 'dart:convert';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';

/// AppSync error types that mean "try again later": a timeout, throttling or
/// an internal failure says nothing about the request itself.
const _transientGraphQLErrors = [
  'Timeout',
  'Unhandled',
  'Throttl',
  'ProvisionedThroughput',
  'Internal',
  'Unavailable',
];

/// Maps an AppSync `errorType` to an app error code. Transient failures are
/// NETWORK_OFFLINE, which callers retry with backoff, so a passing outage
/// never discards data; a refused identity is FORBIDDEN; anything else
/// (including GraphQL validation errors, which have no type) is a malformed
/// request, VALIDATION_ERROR, which callers do not retry.
ErrorCode graphQLErrorCode(String? errorType) {
  if (errorType == 'Unauthorized') return ErrorCode.forbidden;
  if (errorType != null && _transientGraphQLErrors.any(errorType.contains)) {
    return ErrorCode.networkOffline;
  }
  return ErrorCode.validationError;
}

/// Decodes a custom operation's AWSJSON result, which may arrive as a JSON
/// string or as an object, and turns an `{error: {code, message}}` envelope
/// into an [AppError] (docs/API.md, backend/contracts/fixtures).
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

/// Parses a `tagFitcheck` result. A category the app does not track goes to
/// `skipped` (third line of defence for BR-10, after the prompt and the
/// Lambda filter).
TaggingResult parseTaggingResult(Json json) {
  final items = <DraftItem>[];
  final skipped = <SkippedItem>[
    for (final s in json['skipped'] as List<Object?>? ?? const [])
      SkippedItem(
        name: (s! as Json).str('name'),
        category: (s as Json).str('category'),
      ),
  ];
  for (final raw in json['items'] as List<Object?>? ?? const []) {
    final item = raw! as Json;
    final category = ItemCategory.tryParse(item['category']);
    if (category == null) {
      skipped.add(
        SkippedItem(
          name: item.str('name'),
          category: item.strOrNull('category') ?? 'UNKNOWN',
        ),
      );
      continue;
    }
    items.add(
      DraftItem(
        name: item.str('name'),
        category: category,
        description: item.strOrNull('description') ?? '',
        wornOn: item.strOrNull('wornOn') ?? '',
        sourcePhotoIndexes: [
          for (final i
              in item['sourcePhotoIndexes'] as List<Object?>? ?? const [])
            (i! as num).toInt(),
        ],
        confidence: item.numberOrNull('confidence') ?? 0.5,
      ),
    );
  }
  return TaggingResult(
    items: items,
    skipped: skipped,
    modelId: json.strOrNull('modelId') ?? '',
  );
}

List<Place> parsePlaces(Json json) => [
  for (final p in json['places'] as List<Object?>? ?? const [])
    Place.fromJson(p! as Json),
];
