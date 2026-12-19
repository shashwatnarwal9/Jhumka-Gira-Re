// Contract tests (Dart side): the app decodes every shared fixture the same
// way whether the AWSJSON result arrives as a string or as an object.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/data/api_codec.dart';

Json fixture(String name) =>
    jsonDecode(File('../contracts/fixtures/$name.json').readAsStringSync())
        as Json;

Object? graphqlField(Json f) =>
    ((f['graphql']! as Json)['data']! as Json).values.single;

void main() {
  for (final name in [
    'push_positions',
    'get_trip_path',
    'find_places_along',
    'tag_fitcheck',
    'delete_trip_data',
  ]) {
    test('$name: AWSJSON string and object decode identically', () {
      final f = fixture(name);
      final fromString = decodeOperationResult(graphqlField(f));
      expect(graphqlField(f), isA<String>());
      expect(fromString, decodeOperationResult(f['result']));
    });
  }

  test('pushPositions result parses', () {
    final r = parsePushResult(
      decodeOperationResult(graphqlField(fixture('push_positions'))),
    );
    expect(r.accepted, 2);
    expect(r.rejected, isEmpty);
  });

  test('getTripPath result parses into points in order', () {
    final points = parsePath(
      decodeOperationResult(graphqlField(fixture('get_trip_path'))),
    );
    expect(points, hasLength(2));
    expect(points.first.t.isBefore(points.last.t), isTrue);
    expect(points.first.lat, 28.63275);
  });

  test('an error envelope becomes the matching AppError', () {
    expect(
      () => decodeOperationResult(graphqlField(fixture('error'))),
      throwsA(
        isA<AppError>().having(
          (e) => e.code,
          'code',
          ErrorCode.taggingInvalidOutput,
        ),
      ),
    );
  });

  test('an unknown error code degrades to a retryable error', () {
    expect(
      () => decodeOperationResult('{"error":{"code":"NEW_CODE"}}'),
      throwsA(
        isA<AppError>().having((e) => e.code, 'code', ErrorCode.networkOffline),
      ),
    );
  });

  test('a non-object result is refused', () {
    expect(
      () => decodeOperationResult('[1,2]'),
      throwsA(isA<AppError>()),
    );
    expect(() => decodeOperationResult(null), throwsA(isA<AppError>()));
  });

  test('tagFitcheck result parses: allowed items, skipped, merged watch', () {
    final result = parseTaggingResult(
      decodeOperationResult(graphqlField(fixture('tag_fitcheck'))),
    );
    expect(result.items.map((i) => i.category.wire), [
      'EARRINGS',
      'WATCH',
      'KEYS',
    ]);
    expect(result.items[1].sourcePhotoIndexes, [0, 1]);
    expect(result.skipped.map((s) => s.category), ['CLOTHING', 'CLOTHING']);
    expect(result.modelId, 'apac.amazon.nova-lite-v1:0');
  });

  test('BR-10 an untracked category from the server lands in skipped', () {
    final result = parseTaggingResult(
      decodeOperationResult(
        '{"items":[{"name":"airpods","category":"SELF_TRACKED_DEVICE",'
        '"sourcePhotoIndexes":[0]}],"skipped":[],"modelId":"m"}',
      ),
    );
    expect(result.items, isEmpty);
    expect(result.skipped.single.name, 'airpods');
  });
}
