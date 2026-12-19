import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';

/// Persistence of the signed-in user's trip records. Offline-first: reads and
/// writes hit a local cache immediately; [sync] reconciles with the server.
abstract interface class TripRepository {
  /// All trips, newest first.
  Future<List<Trip>> trips();

  Future<Trip?> activeTrip();

  /// Saves locally (visible at once) and schedules a sync.
  Future<void> saveTrip(Trip trip);

  /// Items of a trip, in the order they were saved.
  Future<List<Item>> items(String tripId);

  Future<void> saveItems(List<Item> items);

  /// Checks of a trip, oldest evidence first.
  Future<List<Check>> checks(String tripId);

  Future<void> saveCheck(Check check);

  /// Lost cases of a trip, oldest first.
  Future<List<LostCase>> lostCases(String tripId);

  Future<void> saveLostCase(LostCase lostCase);

  /// Pushes local changes. `Err(NETWORK_OFFLINE)` keeps them queued.
  Future<Result<void>> sync();

  /// Pushes local changes, then pulls the server copy (startup, sign-in).
  Future<Result<void>> refresh();

  Future<bool> hasUnsyncedChanges();

  /// Removes every locally cached record (sign-out, FR-1.2).
  Future<void> clearLocal();

  /// FR-2.5: the trip and all its records, on the server first, then here.
  /// An Err leaves everything in place.
  Future<Result<void>> deleteTrip(String tripId);
}
