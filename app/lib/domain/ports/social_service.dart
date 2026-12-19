import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';

/// F9 over the social Lambda (docs/API.md). Every call acts as the signed-in
/// user; the server checks friendship (BR-11) and share participation
/// (BR-12) itself.
abstract interface class SocialService {
  Future<Result<SocialOverview>> overview();

  /// FR-9.1, FR-9.3: [name] is required the first time; switching sharing
  /// off deletes the stored position.
  Future<Result<SocialProfile>> setProfile({String? name, bool? sharing});

  /// FR-9.2: a request to [code]'s owner (or the acceptance of theirs);
  /// FRIEND_CODE_UNKNOWN when no one has it.
  Future<Result<Friend>> addFriend(String code);

  Future<Result<Friend>> acceptFriend(String friendId);

  /// Declines, cancels or unfriends; their shared searches end too.
  Future<Result<void>> removeFriend(String friendId);

  /// FR-9.3: FORBIDDEN while sharing is off.
  Future<Result<void>> setPresence(GeoPoint position);

  /// FR-9.5: the new search's id; NOT_FRIENDS unless [friendId] accepted.
  Future<Result<String>> shareLost({
    required String friendId,
    required String tripId,
    required ShareSnapshot snapshot,
  });

  /// FORBIDDEN unless the caller is one of its two participants (also once
  /// it has ended).
  Future<Result<LostShare>> share(String shareId);

  /// FR-9.6: 1 to 500 characters.
  Future<Result<ChatMessage>> sendMessage(String shareId, String text);

  /// Ends the search for both participants and deletes its messages.
  Future<Result<void>> endShare(String shareId);

  /// FR-2.5: the caller's own searches of a trip being deleted.
  Future<Result<void>> deleteTripShares(String tripId);
}
