import 'package:jhumka_gira_re/domain/ports/auth_gateway.dart';

/// Fake backend adapters used when no Amplify backend is configured
/// (`BACKEND=fake`, or an empty `amplify_outputs.dart`). Records then stay
/// local-only (RecordTripRepository without a remote).

/// No accounts in fake mode; "sign out" only clears local data.
class LocalOnlyAuthGateway implements AuthGateway {
  const LocalOnlyAuthGateway();

  @override
  Future<void> signOut() async {}
}
