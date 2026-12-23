import 'package:flutter_test/flutter_test.dart';
import 'package:smart_home_app/models.dart';

void main() {
  group('motion alert schedule', () {
    const overnight = AppSettings(motionAlerts: true, motionDays: [5], motionStartMin: 22 * 60, motionEndMin: 6 * 60);

    test('active on the chosen evening', () {
      expect(overnight.motionWindowActive(DateTime(2026, 12, 18, 23, 0)), isTrue); // Friday 23:00
    });

    test('after midnight belongs to the day the window started', () {
      expect(overnight.motionWindowActive(DateTime(2026, 12, 19, 3, 0)), isTrue); // Saturday 03:00
      expect(overnight.motionWindowActive(DateTime(2026, 12, 18, 3, 0)), isFalse); // Friday 03:00
    });

    test('inactive outside the hours or when switched off', () {
      expect(overnight.motionWindowActive(DateTime(2026, 12, 18, 12, 0)), isFalse);
      expect(overnight.copyWith(motionAlerts: false).motionWindowActive(DateTime(2026, 12, 18, 23, 0)), isFalse);
    });
  });

  test('status parses what the firmware writes', () {
    final s = DeviceStatus.fromMap({
      'mode': 'manual',
      'led1': true,
      'led2': false,
      'motion': true,
      'light': 600,
      'lightPct': 58,
      'dark': false,
      'gas': 'detected',
      'buzzer': true,
      'rssi': -60,
      'uptime': 120,
      'lastSeen': 1766300000000,
    });
    expect(s.mode, LightMode.manual);
    expect(s.gas, GasState.detected);
    expect(s.lightPct, 58);
    expect(s.buzzer, true);
    expect(s.lastSeen, DateTime.fromMillisecondsSinceEpoch(1766300000000));
  });
}
