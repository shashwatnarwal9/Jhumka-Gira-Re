/// Local notifications: the permission they need now, departure checks in M4.
// ignore: one_member_abstracts, grows with departure checks (M4).
abstract interface class DeviceNotifier {
  /// Asks to post notifications (Android 13+ runtime permission). Without it
  /// the tracking foreground-service notice is hidden from the drawer (only
  /// the Task Manager and the in-app pill show tracking).
  Future<bool> requestPermission();
}
