import 'package:amplify_api/amplify_api.dart';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/amplify_outputs.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/core/logger.dart';
import 'package:jhumka_gira_re/data/amplify_auth_gateway.dart';
import 'package:jhumka_gira_re/data/amplify_records.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/data/sqflite_local_store.dart';
import 'package:jhumka_gira_re/presentation/app.dart';

/// Composition root: the only place that wires `data/` adapters into the
/// application layer's providers.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final useAmplify =
      AppConfig.backend == 'amplify' ||
      (AppConfig.backend == 'auto' && amplifyConfig.isNotEmpty);
  if (useAmplify) {
    await Amplify.addPlugins([AmplifyAuthCognito(), AmplifyAPI()]);
    await Amplify.configure(amplifyConfig);
  }
  Log.info('bootstrap', {'backend': useAmplify ? 'amplify' : 'fake'});

  final local = await SqfliteLocalStore.open();
  runApp(
    ProviderScope(
      overrides: [
        tripRepositoryProvider.overrideWithValue(
          RecordTripRepository(
            local,
            remote: useAmplify ? const AmplifyRecords() : null,
          ),
        ),
        authGatewayProvider.overrideWithValue(
          useAmplify
              ? const AmplifyAuthGateway()
              : const LocalOnlyAuthGateway(),
        ),
      ],
      child: JhumkaApp(useAuthenticator: useAmplify),
    ),
  );
}
