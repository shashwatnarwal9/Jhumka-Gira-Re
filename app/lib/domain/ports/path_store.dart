import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';

/// Points the server refused permanently (validation); never retried.
typedef RejectedPoint = ({int index, String code});

typedef PushResult = ({int accepted, List<RejectedPoint> rejected});

/// Server-side path history (Amazon Location Tracker via the geo Lambda).
abstract interface class PathStore {
  /// Err means "retry later" (offline, throttled); per-point refusals are in
  /// the result's `rejected` list.
  Future<Result<PushResult>> pushPositions(
    String tripId,
    List<PathPoint> points,
  );

  /// Sorted by time, without duplicates.
  Future<Result<List<PathPoint>>> tripPath(
    String tripId, {
    DateTime? from,
    DateTime? to,
  });

  /// BR-8: deletes the trip's server path history (and the server's tagging
  /// record for it). Deleting what is already gone succeeds.
  Future<Result<void>> deleteTripData(String tripId);
}
