import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/departure_settings.dart';
import 'package:riverpod/riverpod.dart';

/// FR-5.8: departure-check settings; changes apply from the next trip.
class SettingsController extends AsyncNotifier<DepartureSettings> {
  @override
  Future<DepartureSettings> build() => ref.read(settingsStoreProvider).load();

  Future<Result<void>> save(DepartureSettings settings) async {
    try {
      await ref.read(settingsStoreProvider).save(settings);
    } on AppError catch (e) {
      return Err(e);
    }
    state = AsyncData(settings);
    return const Ok(null);
  }
}

final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, DepartureSettings>(
      SettingsController.new,
    );
