import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/repository.dart';
import 'models.dart';
import 'services/notification_service.dart';

/// Holds the latest data from the repository for all screens, works out whether the
/// board is online, and turns new events into notifications.
class AppState extends ChangeNotifier {
  AppState(this.repo, this.notifications) {
    _subs = [
      repo.watchStatus().listen((s) {
        status = s;
        statusLoaded = true;
        _checkOnline();
        notifyListeners();
      }, onError: _onError),
      repo.watchControl().listen((c) {
        control = c;
        notifyListeners();
      }, onError: _onError),
      repo.watchAppSettings().listen((a) {
        appSettings = a;
        notifyListeners();
      }, onError: _onError),
      repo.watchHistory().listen((h) {
        history = h;
        notifyListeners();
      }, onError: _onError),
      repo.newEvents().listen(_onEvent, onError: _onError),
    ];
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkOnline();
      notifyListeners(); // refreshes "updated 5 s ago"
    });
  }

  static const offlineAfter = Duration(seconds: 15);

  final DeviceRepository repo;
  final NotificationService notifications;
  late final List<StreamSubscription<Object?>> _subs;
  late final Timer _timer;

  DeviceStatus? status;
  bool statusLoaded = false;
  ControlState control = const ControlState();
  AppSettings appSettings = const AppSettings();
  List<HistoryEvent> history = const [];
  String? error;

  /// null until the first status arrives.
  bool? online;

  Duration? get sinceLastUpdate {
    final seen = status?.lastSeen;
    return seen == null ? null : repo.serverNow().difference(seen);
  }

  /// The app asked for something the board hasn't done yet.
  bool get commandPending {
    final s = status;
    if (s == null || online != true) return false;
    if (control.mode != s.mode) return true;
    return control.mode == LightMode.manual && (control.led1 != s.led1 || control.led2 != s.led2);
  }

  void _onError(Object e) {
    error = e.toString();
    notifyListeners();
  }

  void _checkOnline() {
    if (!statusLoaded) return;
    final since = sinceLastUpdate;
    final now = since != null && since < offlineAfter;
    if (now == online) return;
    final was = online;
    online = now;
    if (was == true && !now) {
      repo.logEvent('network', 'Board disconnected');
      if (appSettings.systemAlerts) {
        notifications.show('ESP8266 disconnected', 'No data from the board for 15 seconds.');
      }
    } else if (was == false && now && appSettings.systemAlerts) {
      notifications.show('ESP8266 back online', 'The board is sending data again.');
    }
  }

  void _onEvent(HistoryEvent e) {
    final a = appSettings;
    switch (e.type) {
      case 'gas' when a.gasAlerts:
        final detected = e.msg.toLowerCase().contains('detected');
        notifications.show(
          detected ? 'Gas detected!' : 'Gas cleared',
          detected ? 'The MQ-5 sensor detected gas. The local buzzer is on.' : 'Gas level is back to normal.',
          critical: detected,
        );
      case 'motion' when a.motionWindowActive(DateTime.now()):
        notifications.show('Motion detected', 'Someone is moving in the room.');
    }
  }

  // ----- Commands -----
  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      _onError(e);
    }
  }

  Future<void> setMode(LightMode mode) => _run(() {
    // Entering Manual keeps the lights as they are right now.
    if (mode == LightMode.manual && control.mode != LightMode.manual) {
      return repo.setControl(mode: mode, led1: status?.led1 ?? false, led2: status?.led2 ?? false);
    }
    return repo.setControl(mode: mode);
  });

  /// Switching a single LED moves the system to Manual mode.
  Future<void> setLed(int which, bool on) => _run(() {
    final manual = control.mode == LightMode.manual;
    final l1 = manual ? control.led1 : (status?.led1 ?? false);
    final l2 = manual ? control.led2 : (status?.led2 ?? false);
    return repo.setControl(mode: LightMode.manual, led1: which == 1 ? on : l1, led2: which == 2 ? on : l2);
  });

  Future<void> setAll(bool on) => _run(() => repo.setControl(mode: LightMode.manual, led1: on, led2: on));

  Future<void> updateSettings(ControlSettings s) => _run(() => repo.updateSettings(s));

  Future<void> updateAppSettings(AppSettings s) {
    appSettings = s; // show the change straight away
    notifyListeners();
    return _run(() => repo.updateAppSettings(s));
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _timer.cancel();
    repo.dispose();
    super.dispose();
  }
}

/// Gives every screen access to the [AppState].
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
