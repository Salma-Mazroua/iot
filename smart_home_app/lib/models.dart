// Data shapes stored under /smartHome in Firebase Realtime Database.
// They match what the ESP8266 firmware writes (see smart_home_esp8266/README.md).

enum LightMode {
  auto('auto', 'Automatic'),
  manual('manual', 'Manual'),
  off('off', 'Lights Off');

  const LightMode(this.key, this.label);
  final String key;
  final String label;

  static LightMode parse(Object? s) => LightMode.values.firstWhere((m) => m.key == s, orElse: () => LightMode.auto);
}

enum GasState {
  warming('warming', 'Warming up'),
  ok('ok', 'Normal'),
  detected('detected', 'Gas detected');

  const GasState(this.key, this.label);
  final String key;
  final String label;

  static GasState parse(Object? s) => GasState.values.firstWhere((g) => g.key == s, orElse: () => GasState.ok);
}

Map<String, Object?> asMap(Object? v) =>
    v is Map ? v.map((k, val) => MapEntry(k.toString(), val)) : <String, Object?>{};
bool asBool(Object? v, [bool def = false]) => v is bool ? v : def;
int asInt(Object? v, [int def = 0]) => v is num ? v.toInt() : def;
double? asDouble(Object? v) => v is num ? v.toDouble() : null;
DateTime? asTime(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;

/// Live state the board writes to /smartHome/status.
class DeviceStatus {
  const DeviceStatus({
    required this.mode,
    required this.led1,
    required this.led2,
    required this.motion,
    required this.light,
    required this.lightPct,
    required this.dark,
    required this.gas,
    required this.buzzer,
    required this.rssi,
    required this.uptime,
    required this.lastSeen,
  });

  final LightMode mode;
  final bool led1, led2, motion, dark, buzzer;
  final int light, lightPct, rssi, uptime;
  final GasState gas;
  final DateTime? lastSeen;

  factory DeviceStatus.fromMap(Map<String, Object?> m) => DeviceStatus(
    mode: LightMode.parse(m['mode']),
    led1: asBool(m['led1']),
    led2: asBool(m['led2']),
    motion: asBool(m['motion']),
    light: asInt(m['light']),
    lightPct: asInt(m['lightPct']),
    dark: asBool(m['dark']),
    gas: GasState.parse(m['gas']),
    buzzer: asBool(m['buzzer']),
    rssi: asInt(m['rssi']),
    uptime: asInt(m['uptime']),
    lastSeen: asTime(m['lastSeen']),
  );
}

/// Values the app can change; the board reads them from /smartHome/control/settings.
class ControlSettings {
  const ControlSettings({this.darkThreshold = 125, this.offDelaySec = 10});

  final int darkThreshold; // 0..1023
  final int offDelaySec;

  factory ControlSettings.fromMap(Map<String, Object?> m) =>
      ControlSettings(darkThreshold: asInt(m['darkThreshold'], 125), offDelaySec: asInt(m['offDelaySec'], 10));

  Map<String, Object?> toMap() => {'darkThreshold': darkThreshold, 'offDelaySec': offDelaySec};

  ControlSettings copyWith({int? darkThreshold, int? offDelaySec}) =>
      ControlSettings(darkThreshold: darkThreshold ?? this.darkThreshold, offDelaySec: offDelaySec ?? this.offDelaySec);
}

/// Commands from the app: /smartHome/control.
class ControlState {
  const ControlState({
    this.mode = LightMode.auto,
    this.led1 = false,
    this.led2 = false,
    this.settings = const ControlSettings(),
  });

  final LightMode mode;
  final bool led1, led2;
  final ControlSettings settings;

  factory ControlState.fromMap(Map<String, Object?> m) => ControlState(
    mode: LightMode.parse(m['mode']),
    led1: asBool(m['led1']),
    led2: asBool(m['led2']),
    settings: ControlSettings.fromMap(asMap(m['settings'])),
  );
}

/// One entry of /smartHome/history.
class HistoryEvent {
  const HistoryEvent({required this.id, required this.type, required this.msg, required this.ts});

  final String id;
  final String type; // motion | led | gas | mode | network
  final String msg;
  final DateTime ts;

  factory HistoryEvent.fromMap(String id, Map<String, Object?> m) => HistoryEvent(
    id: id,
    type: (m['type'] ?? 'other').toString(),
    msg: (m['msg'] ?? '').toString(),
    ts: asTime(m['ts']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  bool get isAlert => const {'gas', 'network'}.contains(type);
}

/// One statistics sample from /smartHome/readings (one per minute).
class Reading {
  const Reading({
    required this.ts,
    this.lightPct,
    this.motions = 0,
    this.gas = false,
    this.led1 = false,
    this.led2 = false,
  });

  final DateTime ts;
  final int? lightPct;
  final int motions;
  final bool gas, led1, led2;

  factory Reading.fromMap(Map<String, Object?> m) => Reading(
    ts: asTime(m['ts']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    lightPct: m['lightPct'] is num ? asInt(m['lightPct']) : null,
    motions: asInt(m['motions']),
    gas: asBool(m['gas']),
    led1: asBool(m['led1']),
    led2: asBool(m['led2']),
  );
}

/// App-only preferences: /smartHome/appSettings. The board never reads these.
class AppSettings {
  const AppSettings({
    this.gasAlerts = true,
    this.systemAlerts = true,
    this.motionAlerts = false,
    this.motionDays = const [1, 2, 3, 4, 5, 6, 7],
    this.motionStartMin = 22 * 60,
    this.motionEndMin = 6 * 60,
  });

  final bool gasAlerts, systemAlerts, motionAlerts;
  final List<int> motionDays; // DateTime.weekday values, 1 = Monday
  final int motionStartMin, motionEndMin; // minutes after midnight

  factory AppSettings.fromMap(Map<String, Object?> m) {
    final days = m['motionDays'];
    return AppSettings(
      gasAlerts: asBool(m['gasAlerts'], true),
      systemAlerts: asBool(m['systemAlerts'], true),
      motionAlerts: asBool(m['motionAlerts'], false),
      motionDays: days is List ? days.whereType<num>().map((d) => d.toInt()).toList() : const [1, 2, 3, 4, 5, 6, 7],
      motionStartMin: asInt(m['motionStartMin'], 22 * 60),
      motionEndMin: asInt(m['motionEndMin'], 6 * 60),
    );
  }

  Map<String, Object?> toMap() => {
    'gasAlerts': gasAlerts,
    'systemAlerts': systemAlerts,
    'motionAlerts': motionAlerts,
    'motionDays': motionDays,
    'motionStartMin': motionStartMin,
    'motionEndMin': motionEndMin,
  };

  AppSettings copyWith({
    bool? gasAlerts,
    bool? systemAlerts,
    bool? motionAlerts,
    List<int>? motionDays,
    int? motionStartMin,
    int? motionEndMin,
  }) => AppSettings(
    gasAlerts: gasAlerts ?? this.gasAlerts,
    systemAlerts: systemAlerts ?? this.systemAlerts,
    motionAlerts: motionAlerts ?? this.motionAlerts,
    motionDays: motionDays ?? this.motionDays,
    motionStartMin: motionStartMin ?? this.motionStartMin,
    motionEndMin: motionEndMin ?? this.motionEndMin,
  );

  /// True if a motion alert should be sent at [t]. A window like 22:00–06:00 crosses
  /// midnight, so the hours after midnight belong to the day the window started.
  bool motionWindowActive(DateTime t) {
    if (!motionAlerts) return false;
    final min = t.hour * 60 + t.minute;
    if (motionStartMin == motionEndMin) return motionDays.contains(t.weekday);
    if (motionStartMin < motionEndMin) {
      return motionDays.contains(t.weekday) && min >= motionStartMin && min < motionEndMin;
    }
    if (min >= motionStartMin) return motionDays.contains(t.weekday);
    if (min < motionEndMin) {
      final yesterday = t.weekday == 1 ? 7 : t.weekday - 1;
      return motionDays.contains(yesterday);
    }
    return false;
  }
}
