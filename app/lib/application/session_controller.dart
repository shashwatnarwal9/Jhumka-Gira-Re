import 'package:jhumka_gira_re/application/providers.dart';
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
    await repo.sync();
    if (!discardUnsynced && await repo.hasUnsyncedChanges()) {
      return Err.of(ErrorCode.networkOffline, 'unsynced changes');
    }
    await repo.clearLocal();
    await _ref.read(authGatewayProvider).signOut();
    _ref.invalidate(tripControllerProvider);
    return const Ok(null);
  }
}

final sessionControllerProvider = Provider<SessionController>(
  SessionController.new,
);
