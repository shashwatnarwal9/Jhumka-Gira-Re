import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/ports/auth_gateway.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';

/// Fake backend adapters used when no Amplify backend is configured
/// (`BACKEND=fake`, or an empty `amplify_outputs.dart`). Records then stay
/// local-only (RecordTripRepository without a remote).

/// No accounts in fake mode; "sign out" only clears local data.
class LocalOnlyAuthGateway implements AuthGateway {
  const LocalOnlyAuthGateway();

  @override
  Future<void> signOut() async {}
}

/// Accepts every upload; the path lives in the local position buffer.
class LocalOnlyPathStore implements PathStore {
  const LocalOnlyPathStore();

  @override
  Future<Result<PushResult>> pushPositions(
    String tripId,
    List<PathPoint> points,
  ) async => Ok((accepted: points.length, rejected: const []));

  @override
  Future<Result<List<PathPoint>>> tripPath(
    String tripId, {
    DateTime? from,
    DateTime? to,
  }) async => const Ok([]);
}
