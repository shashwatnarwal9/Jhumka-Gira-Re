import 'package:geolocator/geolocator.dart';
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
