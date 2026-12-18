import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';

/// Persistence of the signed-in user's trip records. Offline-first: reads and
/// writes hit a local cache immediately; [sync] reconciles with the server.
abstract interface class TripRepository {
  /// All trips, newest first.
  Future<List<Trip>> trips();

  Future<Trip?> activeTrip();

  /// Saves locally (visible at once) and schedules a sync.
  Future<void> saveTrip(Trip trip);

  /// Pushes local changes. `Err(NETWORK_OFFLINE)` keeps them queued.
  Future<Result<void>> sync();

  /// Pushes local changes, then pulls the server copy (startup, sign-in).
  Future<Result<void>> refresh();

  Future<bool> hasUnsyncedChanges();

  /// Removes every locally cached record (sign-out, FR-1.2).
  Future<void> clearLocal();
}
