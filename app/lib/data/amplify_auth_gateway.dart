import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:jhumka_gira_re/domain/ports/auth_gateway.dart';

class AmplifyAuthGateway implements AuthGateway {
  const AmplifyAuthGateway();

  @override
  Future<void> signOut() => Amplify.Auth.signOut();
}
