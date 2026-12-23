import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../widgets/common.dart';

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final active = activeAlerts(state);
    final a = state.appSettings;
    final past = state.history.where((e) => e.isAlert).take(30).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Alerts & Notifications')),
      body: PageList(
        children: [
          const TopNotices(),
          const SectionTitle('Right now'),
          if (active.isEmpty)
            Card(
              child: ListTile(
                leading: Icon(Icons.verified_user_outlined, color: Colors.green.shade600),
                title: const Text('All clear'),
                subtitle: const Text('No gas detected, board connected.'),
              ),
            )
          else
            for (final al in active) AlertCard(al),
          const SectionTitle('Notify me about'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.local_fire_department),
                  title: const Text('Gas alerts'),
                  subtitle: const Text('When the MQ-5 detects gas and when it clears'),
                  value: a.gasAlerts,
                  onChanged: (v) => state.updateAppSettings(a.copyWith(gasAlerts: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.wifi_off),
                  title: const Text('System alerts'),
                  subtitle: const Text('When the ESP8266 stops sending data'),
                  value: a.systemAlerts,
                  onChanged: (v) => state.updateAppSettings(a.copyWith(systemAlerts: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.directions_walk),
                  title: const Text('Motion alerts'),
                  subtitle: Text(
                    a.motionAlerts
                        ? 'Only ${formatMinutes(a.motionStartMin)}–${formatMinutes(a.motionEndMin)} on the chosen days '
                              '(change in Settings)'
                        : 'Off — turn on for night or away-from-home monitoring',
                  ),
                  value: a.motionAlerts,
                  onChanged: (v) => state.updateAppSettings(a.copyWith(motionAlerts: v)),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'The buzzer on the board works even when the phone or the internet is off. '
              'The MQ-5 is a learning sensor, not a certified gas alarm.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const SectionTitle('Recent alerts'),
          Card(
            child: past.isEmpty
                ? const ListTile(title: Text('No alerts recorded'))
                : Column(children: [for (final e in past) EventTile(e, showDate: true)]),
          ),
        ],
      ),
    );
  }
}
