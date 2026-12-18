import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:jhumka_gira_re/data/sqflite_local_store.dart';
import 'package:jhumka_gira_re/domain/ports/notifier.dart';
import 'package:sqflite/sqflite.dart';

const _channelId = 'departure_checks';
const _channelName = 'Departure checks';
const _channelDescription =
    'Asks "Still have everything?" when you leave a place you stayed at.';
const _allGood = 'all_good';
const _checkItems = 'check_items';

/// The check a notification is about: `<tripId>|<checkId>` (UUIDs).
String _payload(CheckRef ref) => '${ref.tripId}|${ref.checkId}';

CheckRef? _parse(String? payload) {
  final parts = payload?.split('|');
  if (parts == null || parts.length != 2) return null;
  return (tripId: parts[0], checkId: parts[1]);
}

/// A stable notification id per check (FNV-1a, 31 bits).
int _notificationId(String checkId) {
  var hash = 0x811c9dc5;
  for (final unit in checkId.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

Future<void> _recordQuickAnswer(Database db, CheckRef ref) => db.insert(
  'quick_answers',
  {
    'trip_id': ref.tripId,
    'check_id': ref.checkId,
    'at': DateTime.now().toUtc().millisecondsSinceEpoch,
  },
);

/// FR-5.3: "All good" (`showsUserInterface: false`) always runs here, in a
/// separate background isolate started by the plugin, whether or not the app
/// is alive. It only records the tap; the app applies it (and saves the
/// check as ANSWERED) the next time it runs, within seconds during a trip.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationAction(NotificationResponse r) async {
  final ref = _parse(r.payload);
  if (r.actionId != _allGood || ref == null) return;
  final store = await SqfliteLocalStore.open();
  // The app's main isolate may hold a short write lock: retry briefly rather
  // than lose the tap.
  for (var attempt = 1; ; attempt++) {
    try {
      await _recordQuickAnswer(store.db, ref);
      return;
    } on DatabaseException {
      if (attempt == 5) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 200 * attempt));
    }
  }
}

/// [DeviceNotifier] over flutter_local_notifications.
class LocalNotifier implements DeviceNotifier {
  LocalNotifier._(this._plugin, this._db);

  final FlutterLocalNotificationsPlugin _plugin;
  final Database _db;
  final _opened = StreamController<CheckRef>.broadcast();
  var _launchTaken = false;

  static Future<LocalNotifier> init(Database db) async {
    final plugin = FlutterLocalNotificationsPlugin();
    late final LocalNotifier notifier;
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) => notifier._onResponse(r),
      onDidReceiveBackgroundNotificationResponse:
          onBackgroundNotificationAction,
    );
    await plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.high,
          ),
        );
    return notifier = LocalNotifier._(plugin, db);
  }

  void _onResponse(NotificationResponse r) {
    final ref = _parse(r.payload);
    if (ref == null) return;
    if (r.actionId == _allGood) {
      // Normally handled in the background isolate; same effect if not.
      unawaited(_recordQuickAnswer(_db, ref));
      return;
    }
    _opened.add(ref); // the notification itself or "Check items"
  }

  @override
  Future<bool> requestPermission() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission() ??
      false;

  @override
  Future<void> showDepartureCheck({
    required String tripId,
    required String checkId,
    required String body,
  }) => _plugin.show(
    id: _notificationId(checkId),
    title: 'Still have everything?',
    body: body,
    payload: _payload((tripId: tripId, checkId: checkId)),
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        styleInformation: BigTextStyleInformation(body),
        actions: const [
          AndroidNotificationAction(_allGood, 'All good'),
          AndroidNotificationAction(
            _checkItems,
            'Check items',
            showsUserInterface: true,
          ),
        ],
      ),
    ),
  );

  @override
  Future<void> cancelDepartureCheck(String checkId) =>
      _plugin.cancel(id: _notificationId(checkId));

  @override
  Future<List<QuickAnswer>> pendingQuickAnswers() async => [
    for (final row in await _db.query('quick_answers', orderBy: 'id'))
      (
        id: row['id']! as int,
        tripId: row['trip_id']! as String,
        checkId: row['check_id']! as String,
        at: DateTime.fromMillisecondsSinceEpoch(row['at']! as int, isUtc: true),
      ),
  ];

  @override
  Future<void> removeQuickAnswers(List<int> ids) async {
    if (ids.isEmpty) return;
    await _db.delete(
      'quick_answers',
      where: 'id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
    );
  }

  @override
  Stream<CheckRef> get openedChecks => _opened.stream;

  @override
  Future<CheckRef?> takeLaunchCheck() async {
    if (_launchTaken) return null;
    _launchTaken = true;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (!(details?.didNotificationLaunchApp ?? false)) return null;
    final response = details!.notificationResponse;
    if (response?.actionId == _allGood) return null;
    return _parse(response?.payload);
  }
}
