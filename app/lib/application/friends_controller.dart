import 'dart:async';

import 'package:jhumka_gira_re/application/lost_mode_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/logger.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/friends.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:jhumka_gira_re/domain/ports/social_service.dart';
import 'package:riverpod/misc.dart';
import 'package:riverpod/riverpod.dart';

Duration? _noRetry(int _, Object _) => null;

/// F9: the Friends screen's data (`getSocial`) and every change to it. The
/// server owns the rules (BR-11, BR-12); each change reloads the overview.
class FriendsController extends AsyncNotifier<SocialOverview> {
  SocialService get _service => ref.read(socialServiceProvider);

  @override
  Future<SocialOverview> build() async =>
      switch (await ref.read(socialServiceProvider).overview()) {
        Ok(:final value) => value,
        Err(:final error) => throw error,
      };

  /// FR-9.1
  Future<Result<void>> setName(String name) =>
      _change(() => _service.setProfile(name: name.trim()));

  /// FR-9.3: on sends this phone's position at once; off makes the server
  /// delete the stored one.
  Future<Result<void>> setSharing({required bool on}) async {
    final result = await _change(() => _service.setProfile(sharing: on));
    if (result.isOk && on) {
      await ref.read(presenceControllerProvider).update(force: true);
    }
    return result;
  }

  /// FR-9.2: a code that cannot be one is refused without a call.
  Future<Result<void>> add(String code) async {
    final normal = normaliseFriendCode(code);
    if (normal == null) {
      return Err.of(
        ErrorCode.validationError,
        'A friend code is 6 letters and digits.',
      );
    }
    return _change(() => _service.addFriend(normal));
  }

  Future<Result<void>> accept(String friendId) =>
      _change(() => _service.acceptFriend(friendId));

  /// Declines, cancels or unfriends.
  Future<Result<void>> remove(String friendId) =>
      _change(() => _service.removeFriend(friendId));

  /// FR-9.5: shares [args]'s lost item (window, highlighted path, the most
  /// likely places found so far) with [friendId]; the new search's id.
  Future<Result<String>> askFriend(LostModeArgs args, String friendId) async {
    final lost = await ref.read(lostModeControllerProvider(args).future);
    final result = await _service.shareLost(
      friendId: friendId,
      tripId: args.tripId,
      snapshot: buildShareSnapshot(
        itemName: lost.item.name,
        windowStart: lost.window.start,
        windowEnd: lost.window.end,
        path: [for (final p in lost.segment) p.geo],
        places: ref.read(lostPlacesProvider(args)).value ?? const [],
      ),
    );
    if (result.isOk) ref.invalidateSelf();
    return result;
  }

  Future<Result<void>> _change<T>(Future<Result<T>> Function() call) async {
    if (await call() case Err(:final error)) return Err(error);
    ref.invalidateSelf();
    return const Ok(null);
  }
}

final friendsControllerProvider =
    AsyncNotifierProvider<FriendsController, SocialOverview>(
      FriendsController.new,
      retry: _noRetry, // the screen has a Retry button
    );

/// FR-9.5: who to ask about a lost item: accepted friends, those with a
/// fresh position nearest to its most likely place first.
final FutureProviderFamily<List<Friend>, LostModeArgs> friendsToAskProvider =
    FutureProvider.autoDispose.family<List<Friend>, LostModeArgs>((
      ref,
      args,
    ) async {
      final overview = await ref.watch(friendsControllerProvider.future);
      final lost = await ref.watch(lostModeControllerProvider(args).future);
      final places = ref.watch(lostPlacesProvider(args)).value ?? const [];
      final likeliest = places.isEmpty
          ? null
          : places.reduce((a, b) => b.estimate > a.estimate ? b : a);
      return friendsByDistance(
        overview.friends,
        likeliest?.place.geo ?? lost.segment.lastOrNull?.geo,
        ref.read(clockProvider).now(),
      );
    }, retry: _noRetry);

/// FR-9.3: sends this phone's position, rounded (BR-11), while sharing is
/// on: when the app opens or comes back ([update]) and from trip fixes, at
/// most once every [interval]. It never asks for a permission.
class PresenceController {
  PresenceController(this._ref) {
    _ref.onDispose(() => _registeredWith?.removeFixListener(_onFix));
  }

  static const interval = Duration(minutes: 5);

  final Ref _ref;
  TrackingController? _registeredWith;
  DateTime? _lastTry;
  var _sending = false;

  /// The app opened or came back: fresh friends (new requests, the Home
  /// badge), then a position if one is due.
  Future<void> refresh() {
    _ref.invalidate(friendsControllerProvider);
    return update();
  }

  Future<void> update({bool force = false}) async {
    // The tracking controller is recreated on sign-out: listen to the live one.
    final tracking = _ref.read(trackingControllerProvider.notifier);
    if (!identical(tracking, _registeredWith)) {
      _registeredWith?.removeFixListener(_onFix);
      tracking.addFixListener(_onFix);
      _registeredWith = tracking;
    }
    if (!await _due(force: force)) return;
    final source = _ref.read(locationSourceProvider);
    if (await source.check() != LocationAccess.granted) return;
    if (await source.current() case final here?) await _send(here);
  }

  void _onFix(PathPoint fix) => unawaited(
    _due(force: false).then((due) => due ? _send(fix.geo) : null),
  );

  Future<bool> _due({required bool force}) async {
    final last = _lastTry;
    final now = _ref.read(clockProvider).now();
    if (_sending ||
        (!force && last != null && now.difference(last) < interval)) {
      return false;
    }
    try {
      final overview = await _ref.read(friendsControllerProvider.future);
      return overview.profile?.sharing ?? false;
    } on AppError {
      return false; // offline: the next open or fix tries again
    }
  }

  /// Attempts are throttled too, so an offline phone does not retry per fix.
  Future<void> _send(GeoPoint position) async {
    _sending = true;
    _lastTry = _ref.read(clockProvider).now();
    try {
      final result = await _ref
          .read(socialServiceProvider)
          .setPresence(coarsen(position));
      Log.info('presence', {'sent': result.isOk});
    } finally {
      _sending = false;
    }
  }
}

final presenceControllerProvider = Provider<PresenceController>(
  PresenceController.new,
);

/// FR-9.6: one shared search while its screen is open, refreshed every
/// [pollInterval].
class ShareController extends AsyncNotifier<LostShare> {
  ShareController(this.shareId);

  static const pollInterval = Duration(seconds: 5);

  final String shareId;
  var _sends = 0;

  SocialService get _service => ref.read(socialServiceProvider);

  @override
  Future<LostShare> build() async {
    final timer = Timer.periodic(pollInterval, (_) => unawaited(_poll()));
    ref.onDispose(timer.cancel);
    return switch (await _service.share(shareId)) {
      Ok(:final value) => value,
      Err(:final error) => throw error,
    };
  }

  /// A failed refresh keeps what is shown, except that a search that ended
  /// (FORBIDDEN, BR-12) shows as ended. A refresh that overlaps a send is
  /// dropped, so the sent message never blinks out.
  Future<void> _poll() async {
    final sends = _sends;
    final result = await _service.share(shareId);
    if (!ref.mounted || sends != _sends) return;
    switch (result) {
      case Ok(:final value):
        state = AsyncData(value);
      case Err(:final error) when error.code == ErrorCode.forbidden:
        state = AsyncError(error, StackTrace.current);
      case Err():
        break;
    }
  }

  /// FR-9.6: on failure nothing changes (the screen keeps the typed text).
  Future<Result<void>> send(String text) async {
    final body = text.trim();
    if (body.isEmpty) {
      return Err.of(ErrorCode.validationError, 'Type a message first.');
    }
    _sends++;
    final result = await _service.sendMessage(shareId, body);
    if (!ref.mounted) return result;
    switch (result) {
      case Ok(:final value):
        if (state.value case final share?) {
          state = AsyncData(
            share.copyWith(messages: [...share.messages, value]),
          );
        }
        return const Ok(null);
      case Err(:final error):
        return Err(error);
    }
  }

  /// Ends the search for both participants.
  Future<Result<void>> end() async {
    final result = await _service.endShare(shareId);
    if (result.isOk) ref.invalidate(friendsControllerProvider);
    return result;
  }
}

final AsyncNotifierProviderFamily<ShareController, LostShare, String>
shareControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ShareController, LostShare, String>(
      ShareController.new,
      retry: _noRetry,
    );
