import 'dart:async';

import 'package:firebase_database/firebase_database.dart';

import '../models.dart';
import 'repository.dart';

class FirebaseRepository extends DeviceRepository {
  FirebaseRepository() {
    _offsetSub = _db.ref('.info/serverTimeOffset').onValue.listen((e) {
      _offsetMs = asInt(e.snapshot.value);
    });
  }

  final FirebaseDatabase _db = FirebaseDatabase.instance;
  late final DatabaseReference _root = _db.ref('smartHome');
  late final StreamSubscription<DatabaseEvent> _offsetSub;
  int _offsetMs = 0;

  @override
  bool get isDemo => false;

  @override
  String get sourceName => 'Firebase Realtime Database';

  @override
  DateTime serverNow() => DateTime.now().add(Duration(milliseconds: _offsetMs));

  @override
  Stream<DeviceStatus?> watchStatus() => _root.child('status').onValue.map((e) {
    final v = e.snapshot.value;
    return v is Map ? DeviceStatus.fromMap(asMap(v)) : null;
  });

  @override
  Stream<ControlState> watchControl() =>
      _root.child('control').onValue.map((e) => ControlState.fromMap(asMap(e.snapshot.value)));

  @override
  Stream<AppSettings> watchAppSettings() =>
      _root.child('appSettings').onValue.map((e) => AppSettings.fromMap(asMap(e.snapshot.value)));

  @override
  Stream<List<HistoryEvent>> watchHistory({int limit = 200}) =>
      _root.child('history').orderByChild('ts').limitToLast(limit).onValue.map((e) {
        final list = [
          for (final c in e.snapshot.children)
            if (c.value is Map) HistoryEvent.fromMap(c.key ?? '', asMap(c.value)),
        ];
        list.sort((a, b) => b.ts.compareTo(a.ts));
        return list;
      });

  @override
  Stream<HistoryEvent> newEvents() => _root
      .child('history')
      .orderByChild('ts')
      .startAt(serverNow().millisecondsSinceEpoch)
      .onChildAdded
      .where((e) => e.snapshot.value is Map)
      .map((e) => HistoryEvent.fromMap(e.snapshot.key ?? '', asMap(e.snapshot.value)));

  @override
  Stream<List<Reading>> watchReadings(Duration range) => _root
      .child('readings')
      .orderByChild('ts')
      .startAt(serverNow().subtract(range).millisecondsSinceEpoch)
      .onValue
      .map((e) {
        final list = [
          for (final c in e.snapshot.children)
            if (c.value is Map) Reading.fromMap(asMap(c.value)),
        ];
        list.sort((a, b) => a.ts.compareTo(b.ts));
        return list;
      });

  @override
  Future<void> setControl({LightMode? mode, bool? led1, bool? led2}) =>
      _root.child('control').update({'mode': ?mode?.key, 'led1': ?led1, 'led2': ?led2});

  @override
  Future<void> updateSettings(ControlSettings settings) => _root.child('control/settings').set(settings.toMap());

  @override
  Future<void> updateAppSettings(AppSettings settings) => _root.child('appSettings').set(settings.toMap());

  @override
  Future<void> logEvent(String type, String msg) =>
      _root.child('history').push().set({'type': type, 'msg': msg, 'ts': ServerValue.timestamp});

  @override
  void dispose() => _offsetSub.cancel();
}
