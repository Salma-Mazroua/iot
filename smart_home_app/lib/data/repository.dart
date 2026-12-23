import '../models.dart';

/// Where the app reads and writes the system's data. [FirebaseRepository] talks to the
/// real board through Firebase; [DemoRepository] simulates a board so the app can be
/// tried before Firebase or the hardware is ready.
abstract class DeviceRepository {
  bool get isDemo;
  String get sourceName;

  Stream<DeviceStatus?> watchStatus();
  Stream<ControlState> watchControl();
  Stream<AppSettings> watchAppSettings();

  /// Newest first.
  Stream<List<HistoryEvent>> watchHistory({int limit = 200});

  /// Only events added after the call, used for notifications.
  Stream<HistoryEvent> newEvents();

  /// Oldest first.
  Stream<List<Reading>> watchReadings(Duration range);

  /// The server's clock, so "is the board online?" doesn't depend on the phone's clock.
  DateTime serverNow();

  Future<void> setControl({LightMode? mode, bool? led1, bool? led2});
  Future<void> updateSettings(ControlSettings settings);
  Future<void> updateAppSettings(AppSettings settings);
  Future<void> logEvent(String type, String msg);

  void dispose() {}
}
