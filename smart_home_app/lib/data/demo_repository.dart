import 'dart:async';
import 'dart:math';

import '../models.dart';
import 'repository.dart';

/// A pretend board that follows the same rules as the firmware. Used when Firebase
/// isn't configured yet, so the team can try the app without the hardware.
class DemoRepository extends DeviceRepository {
  DemoRepository() {
    _seedPast();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  final _rng = Random();
  final _changes = StreamController<void>.broadcast();
  final _events = StreamController<HistoryEvent>.broadcast();
  late final Timer _timer;
  int _nextId = 0;

  ControlState _control = const ControlState();
  AppSettings _app = const AppSettings();
  final List<HistoryEvent> _history = []; // newest first
  final List<Reading> _readings = []; // oldest first

  // Simulated sensors
  int _light = 520;
  bool _motion = false, _led1 = false, _led2 = false, _gas = false;
  DateTime _lastMotion = DateTime(2000);
  DateTime? _gasUntil;
  int _motionsThisMinute = 0;
  DateTime _lastSample = DateTime.now();

  @override
  bool get isDemo => true;

  @override
  String get sourceName => 'Demo (simulated board)';

  @override
  DateTime serverNow() => DateTime.now();

  Stream<T> _watch<T>(T Function() get) async* {
    yield get();
    await for (final _ in _changes.stream) {
      yield get();
    }
  }

  DeviceStatus _status() => DeviceStatus(
    mode: _control.mode,
    led1: _led1,
    led2: _led2,
    motion: _motion,
    light: _light,
    lightPct: _light * 100 ~/ 1023,
    dark: _light < _control.settings.darkThreshold,
    gas: _gas ? GasState.detected : GasState.ok,
    buzzer: _gas,
    rssi: -58,
    uptime: DateTime.now().difference(_started).inSeconds,
    lastSeen: DateTime.now(),
  );
  final DateTime _started = DateTime.now();

  @override
  Stream<DeviceStatus?> watchStatus() => _watch<DeviceStatus?>(_status);

  @override
  Stream<ControlState> watchControl() => _watch(() => _control);

  @override
  Stream<AppSettings> watchAppSettings() => _watch(() => _app);

  @override
  Stream<List<HistoryEvent>> watchHistory({int limit = 200}) => _watch(() => List.unmodifiable(_history.take(limit)));

  @override
  Stream<HistoryEvent> newEvents() => _events.stream;

  @override
  Stream<List<Reading>> watchReadings(Duration range) => _watch(() {
    final from = DateTime.now().subtract(range);
    return _readings.where((r) => r.ts.isAfter(from)).toList();
  });

  @override
  Future<void> setControl({LightMode? mode, bool? led1, bool? led2}) async {
    if (mode != null && mode != _control.mode) _add('mode', 'Mode changed to ${mode.key}');
    _control = ControlState(
      mode: mode ?? _control.mode,
      led1: led1 ?? _control.led1,
      led2: led2 ?? _control.led2,
      settings: _control.settings,
    );
    _applyLights();
    _changes.add(null);
  }

  @override
  Future<void> updateSettings(ControlSettings settings) async {
    _control = ControlState(mode: _control.mode, led1: _control.led1, led2: _control.led2, settings: settings);
    _changes.add(null);
  }

  @override
  Future<void> updateAppSettings(AppSettings settings) async {
    _app = settings;
    _changes.add(null);
  }

  @override
  Future<void> logEvent(String type, String msg) async => _add(type, msg);

  // ----- Demo tools (shown in Settings only in demo mode) -----
  void simulateMotion() {
    if (!_motion) {
      // Like the firmware: one event per motion session, not per PIR pulse.
      _motionsThisMinute++;
      _add('motion', 'Motion detected');
    }
    _motion = true;
    _lastMotion = DateTime.now();
    _applyLights();
    _changes.add(null);
  }

  void simulateGas() => _gasUntil = DateTime.now().add(const Duration(seconds: 10));

  void toggleDarkness() {
    _light = _light < _control.settings.darkThreshold ? 560 : 60;
    _applyLights();
    _changes.add(null);
  }

  // ----- Simulation -----
  void _add(String type, String msg, [DateTime? at]) {
    final e = HistoryEvent(id: 'demo${_nextId++}', type: type, msg: msg, ts: at ?? DateTime.now());
    _history.insert(0, e);
    if (_history.length > 300) _history.removeLast();
    if (at == null) _events.add(e);
  }

  void _applyLights() {
    final s = _control.settings;
    final dark = _light < s.darkThreshold;
    final (n1, n2) = switch (_control.mode) {
      LightMode.auto => (_motion, _motion && dark),
      LightMode.manual => (_control.led1, _control.led2),
      LightMode.off => (false, false),
    };
    if (n1 != _led1) {
      _led1 = n1;
      _add('led', 'LED 1 turned ${n1 ? 'ON' : 'OFF'}');
    }
    if (n2 != _led2) {
      _led2 = n2;
      _add('led', 'LED 2 turned ${n2 ? 'ON' : 'OFF'}');
    }
  }

  void _tick() {
    final now = DateTime.now();
    final s = _control.settings;

    // Light drifts slowly.
    _light = (_light + _rng.nextInt(21) - 10).clamp(20, 1000);

    if (_rng.nextDouble() < 0.03) simulateMotion();
    if (_motion && now.difference(_lastMotion).inSeconds >= s.offDelaySec) _motion = false;
    _applyLights();

    final gas = _gasUntil != null && now.isBefore(_gasUntil!);
    if (gas != _gas) {
      _gas = gas;
      _add('gas', gas ? 'Gas detected' : 'Gas cleared');
    }

    if (now.difference(_lastSample).inSeconds >= 60) {
      _lastSample = now;
      _readings.add(
        Reading(
          ts: now,
          lightPct: _light * 100 ~/ 1023,
          motions: _motionsThisMinute,
          gas: _gas,
          led1: _led1,
          led2: _led2,
        ),
      );
      _motionsThisMinute = 0;
    }
    _changes.add(null);
  }

  /// Seven days of believable history so the statistics screen has something to show.
  void _seedPast() {
    final now = DateTime.now();
    final start = now.subtract(const Duration(days: 7));
    final events = <HistoryEvent>[];
    for (var t = start; t.isBefore(now); t = t.add(const Duration(minutes: 1))) {
      final h = t.hour + t.minute / 60;
      final daylight = max(0.0, sin((h - 6) / 12 * pi)); // 0 at night, 1 at noon
      final evening = h >= 18 && h <= 23;
      final busy = evening || (h >= 7 && h <= 9);
      final motions = _rng.nextDouble() < (busy ? 0.25 : 0.03) ? 1 + _rng.nextInt(2) : 0;
      final light = (40 + daylight * 600 + _rng.nextInt(40)).round();
      final dark = light < 125;
      _readings.add(
        Reading(ts: t, lightPct: light * 100 ~/ 1023, motions: motions, led1: motions > 0, led2: motions > 0 && dark),
      );
      if (motions > 0 && _rng.nextDouble() < 0.15) {
        events.add(HistoryEvent(id: 'seed${_nextId++}', type: 'motion', msg: 'Motion detected', ts: t));
        events.add(HistoryEvent(id: 'seed${_nextId++}', type: 'led', msg: 'LED 1 turned ON', ts: t));
        events.add(
          HistoryEvent(
            id: 'seed${_nextId++}',
            type: 'led',
            msg: 'LED 1 turned OFF',
            ts: t.add(const Duration(seconds: 25)),
          ),
        );
      }
    }
    final gasAt = now.subtract(const Duration(days: 2, hours: 3));
    events
      ..add(HistoryEvent(id: 'seed${_nextId++}', type: 'gas', msg: 'Gas detected', ts: gasAt))
      ..add(
        HistoryEvent(
          id: 'seed${_nextId++}',
          type: 'gas',
          msg: 'Gas cleared',
          ts: gasAt.add(const Duration(seconds: 40)),
        ),
      )
      ..add(
        HistoryEvent(
          id: 'seed${_nextId++}',
          type: 'network',
          msg: 'Board disconnected',
          ts: now.subtract(const Duration(days: 1, hours: 5)),
        ),
      )
      ..add(
        HistoryEvent(
          id: 'seed${_nextId++}',
          type: 'network',
          msg: 'Board connected to Wi-Fi',
          ts: now.subtract(const Duration(days: 1, hours: 4, minutes: 52)),
        ),
      )
      ..add(
        HistoryEvent(
          id: 'seed${_nextId++}',
          type: 'mode',
          msg: 'Mode changed to auto',
          ts: now.subtract(const Duration(hours: 9)),
        ),
      );
    events.sort((a, b) => b.ts.compareTo(a.ts));
    _history.addAll(events.take(250));
  }

  @override
  void dispose() {
    _timer.cancel();
    _changes.close();
    _events.close();
  }
}
