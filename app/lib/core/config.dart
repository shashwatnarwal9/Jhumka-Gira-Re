/// Compile-time configuration from `--dart-define` values (docs/CONFIG.md).
///
/// Never log [mapApiKey].
abstract final class AppConfig {
  static const mapApiKey = String.fromEnvironment('MAP_API_KEY');
  static const awsRegion = String.fromEnvironment(
    'AWS_REGION',
    defaultValue: 'ap-south-1',
  );
  static const mapStyle = String.fromEnvironment(
    'MAP_STYLE',
    defaultValue: 'Standard',
  );

  /// `gps` (geolocator) or `replay` (recorded trace, FR-3.5).
  static const locationSource = String.fromEnvironment(
    'LOCATION_SOURCE',
    defaultValue: 'gps',
  );
  static const replayTrace = String.fromEnvironment(
    'REPLAY_TRACE',
    defaultValue: 'assets/demo_traces/bazaar_walk.json',
  );
  static const replaySpeed = int.fromEnvironment(
    'REPLAY_SPEED',
    defaultValue: 1,
  );

  /// Defaults for the user-editable settings (FR-5.8).
  static const dwellMinutes = int.fromEnvironment(
    'DWELL_MINUTES',
    defaultValue: 10,
  );
  static const leaveDistanceM = int.fromEnvironment(
    'LEAVE_DISTANCE_M',
    defaultValue: 75,
  );
  static const maxItemPhotos = int.fromEnvironment(
    'MAX_ITEM_PHOTOS',
    defaultValue: 5,
  );

  /// `auto` uses Amplify when `amplify_outputs.dart` is configured, else fakes.
  static const backend = String.fromEnvironment(
    'BACKEND',
    defaultValue: 'auto',
  );
  static const devOverlay = bool.fromEnvironment('DEV_OVERLAY');

  /// Amazon Location Maps v2 style; key-less demo style when no key is set.
  static String get mapStyleUrl => mapApiKey.isEmpty
      ? 'https://demotiles.maplibre.org/style.json'
      : 'https://maps.geo.$awsRegion.amazonaws.com/v2/styles/$mapStyle/descriptor?key=$mapApiKey';
}
