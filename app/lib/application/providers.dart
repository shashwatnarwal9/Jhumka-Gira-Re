import 'package:jhumka_gira_re/core/clock.dart';
import 'package:jhumka_gira_re/domain/ports/auth_gateway.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:jhumka_gira_re/domain/ports/notifier.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';
import 'package:jhumka_gira_re/domain/ports/photo_store.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';
import 'package:jhumka_gira_re/domain/ports/position_buffer.dart';
import 'package:jhumka_gira_re/domain/ports/settings_store.dart';
import 'package:jhumka_gira_re/domain/ports/social_service.dart';
import 'package:jhumka_gira_re/domain/ports/tagging_service.dart';
import 'package:jhumka_gira_re/domain/ports/trip_repository.dart';
import 'package:riverpod/misc.dart' show FutureProviderFamily;
import 'package:riverpod/riverpod.dart';
import 'package:uuid/uuid.dart';

/// Port providers. Adapters are bound in `bootstrap.dart` (composition root)
/// and replaced by fakes in tests.
Never _unbound(String name) =>
    throw UnimplementedError('$name is bound in bootstrap.dart or a test');

final clockProvider = Provider<Clock>((ref) => const SystemClock());

final idGeneratorProvider = Provider<String Function()>(
  (ref) => const Uuid().v4,
);

final tripRepositoryProvider = Provider<TripRepository>(
  (ref) => _unbound('tripRepositoryProvider'),
);

final authGatewayProvider = Provider<AuthGateway>(
  (ref) => _unbound('authGatewayProvider'),
);

final locationSourceProvider = Provider<LocationSource>(
  (ref) => _unbound('locationSourceProvider'),
);

final positionBufferProvider = Provider<PositionBuffer>(
  (ref) => _unbound('positionBufferProvider'),
);

final pathStoreProvider = Provider<PathStore>(
  (ref) => _unbound('pathStoreProvider'),
);

final notifierProvider = Provider<DeviceNotifier>(
  (ref) => _unbound('notifierProvider'),
);

final taggingServiceProvider = Provider<TaggingService>(
  (ref) => _unbound('taggingServiceProvider'),
);

final photoStoreProvider = Provider<PhotoStore>(
  (ref) => _unbound('photoStoreProvider'),
);

/// Display URL of a stored photo (presigned or local file), cached per key.
final FutureProviderFamily<Uri?, String>
photoUrlProvider = // ignore: unnecessary_nullable_for_final_variable_declarations, null = unavailable photo.
FutureProvider.autoDispose.family<Uri?, String>(
  (ref, key) async =>
      (await ref.read(photoStoreProvider).viewUrl(key)).valueOrNull,
);

final placeSearchProvider = Provider<PlaceSearch>(
  (ref) => _unbound('placeSearchProvider'),
);

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => _unbound('settingsStoreProvider'),
);

final socialServiceProvider = Provider<SocialService>(
  (ref) => _unbound('socialServiceProvider'),
);
