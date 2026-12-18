import 'package:jhumka_gira_re/domain/entities/departure_settings.dart';

/// FR-5.8: the user's departure-check settings, kept on the device.
abstract interface class SettingsStore {
  Future<DepartureSettings> load();
  Future<void> save(DepartureSettings settings);
}
