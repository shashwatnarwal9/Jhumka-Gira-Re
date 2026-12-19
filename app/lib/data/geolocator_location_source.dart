import 'package:geolocator/geolocator.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';

/// Real GPS via geolocator with an Android foreground service and a
/// persistent notification while listened to (FR-3.2, NFR-4, NFR-6).
class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource();

  @override
  Future<LocationAccess> check() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.servicesOff;
    }
    return _map(await Geolocator.checkPermission());
  }

  @override
  Future<LocationAccess> request() async {
    final permission = await Geolocator.requestPermission();
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.servicesOff;
    }
    return _map(permission);
  }

  @override
  Stream<PathPoint> positions() =>
      Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Jhumka Gira Re is recording your trip',
            notificationText:
                'Your path helps find lost items. Stop the trip to end it.',
            notificationChannelName: 'Trip tracking',
            setOngoing: true,
          ),
        ),
      ).map(
        (p) => PathPoint(
          lat: p.latitude,
          lng: p.longitude,
          t: p.timestamp.toUtc(),
          accuracy: p.accuracy,
        ),
      );

  /// Network accuracy is enough: the position is rounded to about 110 m.
  @override
  Future<GeoPoint?> current() async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return (lat: p.latitude, lng: p.longitude);
    } on Exception {
      return null; // denied, location off or timed out
    }
  }

  @override
  Future<void> openSettings() => Geolocator.openAppSettings();

  static LocationAccess _map(LocationPermission permission) =>
      switch (permission) {
        LocationPermission.whileInUse ||
        LocationPermission.always => LocationAccess.granted,
        LocationPermission.deniedForever => LocationAccess.permanentlyDenied,
        LocationPermission.denied ||
        LocationPermission.unableToDetermine => LocationAccess.denied,
      };
}
