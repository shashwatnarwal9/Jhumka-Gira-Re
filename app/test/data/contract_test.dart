// Contract tests (Dart side): the app decodes every shared fixture the same
// way whether the AWSJSON result arrives as a string or as an object.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/data/api_codec.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';

Json fixture(String name) =>
    jsonDecode(
          File('../backend/contracts/fixtures/$name.json').readAsStringSync(),
        )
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
    'get_social',
    'get_share',
    'share_lost',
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

  group('F9 social fixtures', () {
    test('TC-44 getSocial parses: a position only for the accepted friend', () {
      final overview = SocialOverview.fromJson(
        decodeOperationResult(graphqlField(fixture('get_social'))),
      );
      expect(overview.profile?.code, 'K7Q2MX');
      expect(overview.profile?.sharing, isTrue);
      final [asha, kabir] = overview.friends;
      expect((asha.name, asha.state), ('Asha', FriendState.friends));
      expect(asha.location?.at, DateTime.utc(2026, 12, 19, 11, 50));
      expect((kabir.state, kabir.location), (FriendState.incoming, null));
      expect(overview.incomingCount, 1);
      expect(overview.shares.single.withName, 'Asha');
    });

    test('TC-46 getShare parses for the friend: names, places, chat', () {
      final share = LostShare.fromJson(
        decodeOperationResult(graphqlField(fixture('get_share')))['share']!
            as Json,
      );
      expect((share.mine, share.otherName), (false, 'Riya'));
      expect(share.snapshot.path, hasLength(3));
      expect(
        share.snapshot.places.first.place.telUri.toString(),
        'tel:+911123456789',
      );
      expect(share.snapshot.places.last.place.phone, isNull);
      expect(share.messages.map((m) => (m.name, m.mine)), [
        ('Riya', false),
        ('Asha', true),
      ]);
    });

    test('TC-45 the snapshot the app sends is the one the Lambda accepts', () {
      final sent =
          ((fixture('share_lost')['eventObjectForm']! as Json)['arguments']!
                  as Json)['snapshot']!
              as Json;
      final encoded = ShareSnapshot.fromJson(sent).toJson();
      expect(jsonDecode(jsonEncode(encoded)), sent);
      expect(
        decodeOperationResult(graphqlField(fixture('share_lost')))['share'],
        {'id': '5b0c6a1e-3d2f-4e8a-9b7c-1a2b3c4d5e6f'},
      );
    });
  });

  test('every Lambda error code is known to the app', () {
    final lambda = File(
      '../backend/amplify/shared/lambda.ts',
    ).readAsStringSync();
    final union = lambda.substring(
      lambda.indexOf('export type ErrorCode'),
      lambda.indexOf(';', lambda.indexOf('export type ErrorCode')),
    );
    final wire = [
      for (final m in RegExp("'([A-Z_]+)'").allMatches(union)) m[1]!,
    ];
    expect(wire, containsAll(['FRIEND_CODE_UNKNOWN', 'NOT_FRIENDS']));
    for (final code in wire) {
      expect(ErrorCode.fromWire(code), isNotNull, reason: code);
    }
    expect(wire, hasLength(ErrorCode.values.length));
  });
}
