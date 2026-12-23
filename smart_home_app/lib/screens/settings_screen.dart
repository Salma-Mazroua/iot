import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/demo_repository.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Values while a slider is being dragged; sent to the cloud when released.
  double? _threshold, _delay;

  static const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = state.control.settings;
    final a = state.appSettings;
    final s = state.status;
    final text = Theme.of(context).textTheme;

    final threshold = _threshold ?? c.darkThreshold.toDouble();
    final delay = _delay ?? c.offDelaySec.toDouble().clamp(5, 120);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageList(
        children: [
          const TopNotices(),
          const SectionTitle('Lighting'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Darkness threshold: ${threshold.round()}', style: text.titleSmall),
                  Text(
                    'Below this LDR reading (0–1023) the room counts as dark and LED 2 joins LED 1. '
                    '${s == null ? '' : 'Current reading: ${s.light} (${s.dark ? 'dark' : 'bright'}).'}',
                    style: text.bodySmall,
                  ),
                  Slider(
                    value: threshold.clamp(0, 1023),
                    max: 1023,
                    divisions: 1023,
                    label: '${threshold.round()}',
                    onChanged: (v) => setState(() => _threshold = v),
                    onChangeEnd: (v) {
                      state.updateSettings(c.copyWith(darkThreshold: v.round()));
                      setState(() => _threshold = null);
                    },
                  ),
                  if (s != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        icon: const Icon(Icons.my_location, size: 18),
                        label: const Text('Use current reading'),
                        onPressed: () => state.updateSettings(c.copyWith(darkThreshold: s.light)),
                      ),
                    ),
                  const Divider(),
                  Text('Automatic turn-off delay: ${delay.round()} s', style: text.titleSmall),
                  Slider(
                    value: delay,
                    min: 5,
                    max: 120,
                    divisions: 23,
                    label: '${delay.round()} s',
                    onChanged: (v) => setState(() => _delay = v),
                    onChangeEnd: (v) {
                      state.updateSettings(c.copyWith(offDelaySec: v.round()));
                      setState(() => _delay = null);
                    },
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Motion notification schedule'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Motion alerts'),
                  subtitle: const Text('Only during the days and hours below'),
                  value: a.motionAlerts,
                  onChanged: (v) => state.updateAppSettings(a.copyWith(motionAlerts: v)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var d = 1; d <= 7; d++)
                        FilterChip(
                          label: Text(_dayNames[d - 1]),
                          selected: a.motionDays.contains(d),
                          onSelected: a.motionAlerts
                              ? (on) {
                                  final days = {...a.motionDays};
                                  on ? days.add(d) : days.remove(d);
                                  state.updateAppSettings(a.copyWith(motionDays: days.toList()..sort()));
                                }
                              : null,
                        ),
                    ],
                  ),
                ),
                ListTile(
                  enabled: a.motionAlerts,
                  leading: const Icon(Icons.schedule),
                  title: const Text('From'),
                  trailing: Text(formatMinutes(a.motionStartMin), style: text.titleMedium),
                  onTap: () =>
                      _pickTime(a.motionStartMin, (m) => state.updateAppSettings(a.copyWith(motionStartMin: m))),
                ),
                ListTile(
                  enabled: a.motionAlerts,
                  leading: const Icon(Icons.schedule),
                  title: const Text('Until'),
                  trailing: Text(formatMinutes(a.motionEndMin), style: text.titleMedium),
                  onTap: () => _pickTime(a.motionEndMin, (m) => state.updateAppSettings(a.copyWith(motionEndMin: m))),
                ),
              ],
            ),
          ),
          const SectionTitle('Notification preferences'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Gas alerts'),
                  value: a.gasAlerts,
                  onChanged: (v) => state.updateAppSettings(a.copyWith(gasAlerts: v)),
                ),
                SwitchListTile(
                  title: const Text('System alerts (board disconnected)'),
                  value: a.systemAlerts,
                  onChanged: (v) => state.updateAppSettings(a.copyWith(systemAlerts: v)),
                ),
              ],
            ),
          ),
          const SectionTitle('System'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.cloud_outlined),
                  title: const Text('Data source'),
                  subtitle: Text(state.repo.sourceName),
                ),
                ListTile(
                  leading: const Icon(Icons.memory),
                  title: const Text('Board'),
                  subtitle: Text(
                    s == null
                        ? 'NodeMCU ESP8266 — no data yet'
                        : 'NodeMCU ESP8266 · up ${_uptime(s.uptime)} · Wi-Fi ${s.rssi} dBm',
                  ),
                ),
              ],
            ),
          ),
          if (state.repo case final DemoRepository demo) ...[
            const SectionTitle('Demo tools'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: demo.simulateMotion,
                      icon: const Icon(Icons.directions_walk),
                      label: const Text('Motion'),
                    ),
                    OutlinedButton.icon(
                      onPressed: demo.toggleDarkness,
                      icon: const Icon(Icons.dark_mode),
                      label: const Text('Dark / bright'),
                    ),
                    OutlinedButton.icon(
                      onPressed: demo.simulateGas,
                      icon: const Icon(Icons.local_fire_department),
                      label: const Text('Gas leak (10 s)'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _uptime(int sec) {
    final d = Duration(seconds: sec);
    if (d.inHours > 0) return '${d.inHours} h ${d.inMinutes % 60} min';
    return '${d.inMinutes} min ${sec % 60} s';
  }

  Future<void> _pickTime(int current, ValueChanged<int> onPicked) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (t != null) onPicked(t.hour * 60 + t.minute);
  }
}
