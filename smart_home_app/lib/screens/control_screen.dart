import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets/common.dart';

class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  double? _delayDrag; // slider value while dragging

  static const _modeHelp = {
    LightMode.auto:
        'Motion turns the lights on. Dark room: LED 1 + LED 2. Bright room: LED 1 only. '
        'They turn off after the delay below with no motion.',
    LightMode.manual:
        'You switch each LED from the app. Motion and light readings don\'t change them, '
        'but motion is still recorded for alerts.',
    LightMode.off: 'Both LEDs stay off and automatic lighting is paused until you pick another mode.',
  };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.status;
    final mode = state.control.mode;
    final settings = state.control.settings;
    final delay = _delayDrag ?? settings.offDelaySec.toDouble().clamp(5, 120);

    return Scaffold(
      appBar: AppBar(title: const Text('Lighting Control')),
      body: PageList(
        children: [
          const TopNotices(),
          const SectionTitle('Mode'),
          SegmentedButton<LightMode>(
            segments: const [
              ButtonSegment(value: LightMode.auto, label: Text('Automatic'), icon: Icon(Icons.auto_mode)),
              ButtonSegment(value: LightMode.manual, label: Text('Manual'), icon: Icon(Icons.touch_app)),
              ButtonSegment(value: LightMode.off, label: Text('Off'), icon: Icon(Icons.power_settings_new)),
            ],
            selected: {mode},
            onSelectionChanged: (sel) => state.setMode(sel.first),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(_modeHelp[mode]!, style: Theme.of(context).textTheme.bodyMedium),
          ),
          if (state.commandPending)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10),
                  Text('Sent — waiting for the board to apply it…'),
                ],
              ),
            ),
          if (state.online == false)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('The board is offline. Commands will apply when it reconnects.'),
            ),
          SectionTitle(
            'Lights',
            trailing: Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: () => state.setAll(true), child: const Text('All on')),
                TextButton(onPressed: () => state.setAll(false), child: const Text('All off')),
              ],
            ),
          ),
          _LedCard(
            name: 'LED 1',
            role: 'Turns on with any motion in Automatic',
            actual: s?.led1,
            requested: mode == LightMode.manual ? state.control.led1 : s?.led1 ?? false,
            onChanged: (v) => _switchLed(state, 1, v),
          ),
          _LedCard(
            name: 'LED 2',
            role: 'Turns on with motion only when the room is dark',
            actual: s?.led2,
            requested: mode == LightMode.manual ? state.control.led2 : s?.led2 ?? false,
            onChanged: (v) => _switchLed(state, 2, v),
          ),
          const SectionTitle('Automatic turn-off delay'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Lights turn off ${delay.round()} s after the last motion (Automatic mode).'),
                  Slider(
                    value: delay,
                    min: 5,
                    max: 120,
                    divisions: 23,
                    label: '${delay.round()} s',
                    onChanged: (v) => setState(() => _delayDrag = v),
                    onChangeEnd: (v) {
                      state.updateSettings(settings.copyWith(offDelaySec: v.round()));
                      setState(() => _delayDrag = null);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _switchLed(AppState state, int which, bool on) {
    if (state.control.mode != LightMode.manual) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Switched to Manual mode'), behavior: SnackBarBehavior.floating));
    }
    state.setLed(which, on);
  }
}

class _LedCard extends StatelessWidget {
  const _LedCard({
    required this.name,
    required this.role,
    required this.actual,
    required this.requested,
    required this.onChanged,
  });

  final String name, role;
  final bool? actual;
  final bool requested;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final on = actual == true;
    final color = on ? Colors.amber.shade700 : Theme.of(context).colorScheme.outline;
    return Card(
      child: SwitchListTile(
        secondary: Icon(on ? Icons.lightbulb : Icons.lightbulb_outline, color: color, size: 30),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${actual == null
              ? 'Unknown'
              : on
              ? 'ON now'
              : 'OFF now'} · $role',
        ),
        value: requested,
        onChanged: onChanged,
      ),
    );
  }
}
