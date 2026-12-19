import 'dart:convert';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/amplify_api.dart';
import 'package:jhumka_gira_re/data/api_codec.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';
import 'package:jhumka_gira_re/domain/ports/social_service.dart';

/// [SocialService] over the social Lambda's custom operations (docs/API.md).
class AmplifySocialService implements SocialService {
  const AmplifySocialService();

  @override
  Future<Result<SocialOverview>> overview() => _run(
    'getSocial',
    'query S { getSocial }',
    const {},
    SocialOverview.fromJson,
    mutation: false,
  );

  @override
  Future<Result<SocialProfile>> setProfile({String? name, bool? sharing}) =>
      _run(
        'setProfile',
        r'mutation P($name: String, $sharing: Boolean) '
            r'{ setProfile(name: $name, sharing: $sharing) }',
        {'name': ?name, 'sharing': ?sharing},
        (r) => SocialProfile.fromJson(_object(r, 'profile')),
      );

  @override
  Future<Result<Friend>> addFriend(String code) => _run(
    'addFriend',
    r'mutation A($code: String!) { addFriend(code: $code) }',
    {'code': code},
    (r) => Friend.fromJson(_object(r, 'friend')),
  );

  @override
  Future<Result<Friend>> acceptFriend(String friendId) => _run(
    'acceptFriend',
    r'mutation C($friendId: ID!) { acceptFriend(friendId: $friendId) }',
    {'friendId': friendId},
    (r) => Friend.fromJson(_object(r, 'friend')),
  );

  @override
  Future<Result<void>> removeFriend(String friendId) => _run(
    'removeFriend',
    r'mutation R($friendId: ID!) { removeFriend(friendId: $friendId) }',
    {'friendId': friendId},
    (_) {},
  );

  @override
  Future<Result<void>> setPresence(GeoPoint position) => _run(
    'setPresence',
    r'mutation L($lat: Float!, $lng: Float!) '
        r'{ setPresence(lat: $lat, lng: $lng) }',
    {'lat': position.lat, 'lng': position.lng},
    (_) {},
  );

  @override
  Future<Result<String>> shareLost({
    required String friendId,
    required String tripId,
    required ShareSnapshot snapshot,
  }) => _run(
    'shareLost',
    r'mutation S($friendId: ID!, $tripId: ID!, $snapshot: AWSJSON!) '
        r'{ shareLost(friendId: $friendId, tripId: $tripId, '
        r'snapshot: $snapshot) }',
    {
      'friendId': friendId,
      'tripId': tripId,
      'snapshot': jsonEncode(snapshot.toJson()),
    },
    (r) => _object(r, 'share').str('id'),
  );

  @override
  Future<Result<LostShare>> share(String shareId) => _run(
    'getShare',
    r'query G($shareId: ID!) { getShare(shareId: $shareId) }',
    {'shareId': shareId},
    (r) => LostShare.fromJson(_object(r, 'share')),
    mutation: false,
  );

  @override
  Future<Result<ChatMessage>> sendMessage(String shareId, String text) => _run(
    'sendMessage',
    r'mutation M($shareId: ID!, $text: String!) '
        r'{ sendMessage(shareId: $shareId, text: $text) }',
    {'shareId': shareId, 'text': text},
    (r) => ChatMessage.fromJson(_object(r, 'message')),
  );

  @override
  Future<Result<void>> endShare(String shareId) => _run(
    'endShare',
    r'mutation E($shareId: ID!) { endShare(shareId: $shareId) }',
    {'shareId': shareId},
    (_) {},
  );

  @override
  Future<Result<void>> deleteTripShares(String tripId) => _run(
    'deleteTripShares',
    r'mutation D($tripId: ID!) { deleteTripShares(tripId: $tripId) }',
    {'tripId': tripId},
    (_) {},
  );

  /// Runs [field]'s operation and parses its AWSJSON result; refusals and
  /// unreadable answers become Errs.
  static Future<Result<T>> _run<T>(
    String field,
    String document,
    Json variables,
    T Function(Json) parse, {
    bool mutation = true,
  }) async {
    try {
      final data = await runGraphQL(
        document,
        variables: variables,
        mutation: mutation,
      );
      return Ok(parse(decodeOperationResult(data[field])));
    } on AppError catch (e) {
      return Err(e);
    } on FormatException catch (e) {
      return Err.of(ErrorCode.validationError, e.message);
    }
  }

  static Json _object(Json result, String key) => switch (result[key]) {
    final Json v => v,
    final v => throw FormatException('Expected an object at "$key"', v),
  };
}
