import 'package:jhumka_gira_re/core/enum_wire.dart';
import 'package:meta/meta.dart';

export 'package:jhumka_gira_re/core/enum_wire.dart';

/// Error codes shared by the app and the Lambdas (docs/ERROR_CODES.md).
enum ErrorCode {
  authRequired('Please sign in again.'),
  forbidden("You don't have access to this."),
  validationError('Something in the request was not valid.'),
  locationPermissionDenied(
    'Location permission is needed to record your path.',
  ),
  locationPermissionPermanentlyDenied(
    'Location is blocked. Enable it in Settings to track trips.',
  ),
  locationServicesOff('Turn on location services to start tracking.'),
  tripAlreadyActive('You already have an active trip. End it first.'),
  tripNotActive('This trip is not active.'),
  illegalStateTransition("That action isn't possible right now."),
  fitcheckAlreadyTaken('This trip already has its fitcheck.'),
  tooManyPhotos('Too many item photos for one fitcheck.'),
  uploadFailed('Photo upload failed. Check your connection and retry.'),
  taggingFailed("Couldn't tag your photos. Add your items by hand."),
  taggingInvalidOutput(
    'The AI answer could not be read. Add your items by hand.',
  ),
  noTrackableItems('No small items found. Add at least one item by hand.'),
  notificationPermissionDenied(
    'Notifications are off, so checks will appear in the app instead.',
  ),
  noPathInWindow('No path was recorded in that time window.'),
  placesUnavailable("Couldn't load nearby places. Try again."),
  networkOffline("You're offline. We'll sync when you're back online."),
  rateLimited('Too many requests. Try again in a minute.'),
  friendCodeUnknown('No one has that friend code. Check it and try again.'),
  notFriends('You can only share with friends who accepted your request.');

  const ErrorCode(this.userMessage);

  /// Message shown to the user; recovery steps live in docs/ERROR_CODES.md.
  final String userMessage;

  /// Parses a Lambda error code; null when unknown.
  static ErrorCode? fromWire(String? wire) {
    for (final code in values) {
      if (code.wire == wire) return code;
    }
    return null;
  }
}

@immutable
class AppError implements Exception {
  const AppError(this.code, [this.message = '']);

  final ErrorCode code;
  final String message;

  @override
  bool operator ==(Object other) =>
      other is AppError && other.code == code && other.message == message;

  @override
  int get hashCode => Object.hash(code, message);

  @override
  String toString() =>
      'AppError(${code.wire}${message.isEmpty ? '' : ': $message'})';
}
