/// A check a notification refers to.
typedef CheckRef = ({String tripId, String checkId});

/// An "All good" tap recorded by the background handler (FR-5.3).
typedef QuickAnswer = ({int id, String tripId, String checkId, DateTime at});

/// Local notifications for departure checks (F5).
abstract interface class DeviceNotifier {
  /// Asks to post notifications (Android 13+ runtime permission). Without it
  /// the tracking foreground-service notice is hidden from the drawer and
  /// departure checks are only shown in the app (FR-5.5).
  Future<bool> requestPermission();

  /// FR-5.2: "Still have everything?" with the actions All good (answers
  /// without opening the app) and Check items (opens the checklist).
  Future<void> showDepartureCheck({
    required String tripId,
    required String checkId,
    required String body,
  });

  Future<void> cancelDepartureCheck(String checkId);

  /// FR-5.3: "All good" taps not applied yet, oldest first.
  Future<List<QuickAnswer>> pendingQuickAnswers();

  Future<void> removeQuickAnswers(List<int> ids);

  /// FR-5.4: checks whose notification or "Check items" was tapped.
  Stream<CheckRef> get openedChecks;

  /// The check whose notification launched the app, once.
  Future<CheckRef?> takeLaunchCheck();
}
