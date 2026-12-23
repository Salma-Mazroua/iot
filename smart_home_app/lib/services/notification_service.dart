import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';

/// Shows alerts as phone notifications on Android/iOS, and as a bar inside the app
/// everywhere else (web, desktop) or while the app is open.
class NotificationService {
  NotificationService(this.messengerKey);

  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _id = 0;

  bool get _mobile =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> init() async {
    if (!_mobile) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }

  Future<void> show(String title, String body, {bool critical = false}) async {
    if (_ready) {
      await _plugin.show(
        id: _id++,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            critical ? 'critical_alerts' : 'alerts',
            critical ? 'Critical alerts' : 'Alerts',
            channelDescription: critical ? 'Gas leak alarms' : 'Motion and system alerts',
            importance: critical ? Importance.max : Importance.defaultImportance,
            priority: critical ? Priority.high : Priority.defaultPriority,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    }
    messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$title — $body'),
          backgroundColor: critical ? Colors.red.shade700 : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
