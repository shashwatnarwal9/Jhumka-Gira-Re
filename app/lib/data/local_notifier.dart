import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:jhumka_gira_re/domain/ports/notifier.dart';

/// [DeviceNotifier] over flutter_local_notifications.
class LocalNotifier implements DeviceNotifier {
  LocalNotifier._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  static Future<LocalNotifier> init() async {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    return LocalNotifier._(plugin);
  }

  @override
  Future<bool> requestPermission() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission() ??
      false;
}
