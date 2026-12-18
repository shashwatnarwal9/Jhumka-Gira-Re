import 'package:jhumka_gira_re/domain/entities/path_point.dart';

typedef BufferedPoint = ({int seq, String tripId, PathPoint point});

/// Durable local store of recorded fixes (FR-3.4, NFR-5). Points stay
/// "pending" until uploaded; uploaded points are kept as the local path.
abstract interface class PositionBuffer {
  Future<void> append(String tripId, PathPoint point);

  /// Oldest pending points first, across all trips.
  Future<List<BufferedPoint>> pending({int limit = 100});

  Future<int> pendingCount();

  /// Takes points out of the pending set (only after a successful upload).
  Future<void> markUploaded(List<int> seqs);

  /// Every locally recorded point of a trip, oldest first.
  Future<List<PathPoint>> path(String tripId);

  Future<void> deleteTrip(String tripId);

  Future<void> clear();
}
