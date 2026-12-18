// ignore: one_member_abstracts, grows with the session needs of later milestones.
abstract interface class AuthGateway {
  Future<void> signOut();
}
