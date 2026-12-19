import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:riverpod/riverpod.dart';

/// Sign-out (FR-1.2): clears locally cached trip data. Unsynced changes are
/// not discarded silently: the caller must confirm with
/// `discardUnsynced: true` after a NETWORK_OFFLINE result.
class SessionController {
  SessionController(this._ref);

  final Ref _ref;

  Future<Result<void>> signOut({bool discardUnsynced = false}) async {
    final repo = _ref.read(tripRepositoryProvider);
    final buffer = _ref.read(positionBufferProvider);
    await _ref.read(trackingControllerProvider.notifier).stop();
    await repo.sync();
    final unsynced =
        await repo.hasUnsyncedChanges() || await buffer.pendingCount() > 0;
    if (!discardUnsynced && unsynced) {
      return Err.of(ErrorCode.networkOffline, 'unsynced changes');
    }
    await repo.clearLocal();
    await buffer.clear();
    await _ref.read(authGatewayProvider).signOut();
    _ref
      ..invalidate(tripControllerProvider)
      ..invalidate(trackingControllerProvider)
      ..invalidate(departureCheckControllerProvider)
      // Another account must not see this one's friends.
      ..invalidate(friendsControllerProvider)
      ..invalidate(presenceControllerProvider);
    return const Ok(null);
  }
}

final sessionControllerProvider = Provider<SessionController>(
  SessionController.new,
);
