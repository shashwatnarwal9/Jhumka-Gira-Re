import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';

enum LocationAccess { granted, denied, permanentlyDenied, servicesOff }

/// A stream of position fixes: real GPS or a replayed trace (FR-3.5).
abstract interface class LocationSource {
  /// Current state, without prompting the user.
  Future<LocationAccess> check();

  /// Shows the system permission prompt when allowed; returns the new state.
  Future<LocationAccess> request();

  /// Fixes while listened to. On Android the real source runs a foreground
  /// service with a persistent notification (FR-3.2); cancel to stop.
  Stream<PathPoint> positions();

  /// One rough fix without the tracking service (FR-9.3), or null when there
  /// is none: no permission, location off or no fix in time.
  Future<GeoPoint?> current();

  Future<void> openSettings();
}
