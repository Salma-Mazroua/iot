import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets/common.dart';
import 'stats_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenTab});
  final void Function(int tab) onOpenTab;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.status;
    final alerts = activeAlerts(state);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Home'),
        actions: [
          IconButton(
            tooltip: 'Statistics',
            icon: const Icon(Icons.insights),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsScreen())),
          ),
        ],
      ),
      body: PageList(
        children: [
          const TopNotices(),
          _ConnectionCard(state: state),
          for (final a in alerts.where((a) => a.title != 'ESP8266 disconnected')) AlertCard(a),
          const SectionTitle('Lighting'),
          _Grid(
            children: [
              _Tile(
                icon: Icons.tune,
                label: 'Mode',
                value: s?.mode.label ?? '--',
                color: scheme.primary,
                onTap: () => onOpenTab(1),
              ),
              _Tile(
                icon: s?.motion == true ? Icons.directions_walk : Icons.accessibility_new,
                label: 'Motion',
                value: s == null ? '--' : (s.motion ? 'Detected' : 'None'),
                color: s?.motion == true ? Colors.blue.shade600 : scheme.outline,
              ),
              _Tile(
                icon: s?.led1 == true ? Icons.lightbulb : Icons.lightbulb_outline,
                label: 'LED 1',
                value: s == null ? '--' : (s.led1 ? 'ON' : 'OFF'),
                color: s?.led1 == true ? Colors.amber.shade700 : scheme.outline,
                onTap: () => onOpenTab(1),
              ),
              _Tile(
                icon: s?.led2 == true ? Icons.lightbulb : Icons.lightbulb_outline,
                label: 'LED 2',
                value: s == null ? '--' : (s.led2 ? 'ON' : 'OFF'),
                color: s?.led2 == true ? Colors.amber.shade700 : scheme.outline,
                onTap: () => onOpenTab(1),
              ),
              _Tile(
                icon: s?.dark == true ? Icons.dark_mode : Icons.light_mode,
                label: 'Room brightness',
                value: s == null ? '--' : (s.dark ? 'Dark' : 'Bright'),
                detail: s == null ? null : '${s.lightPct}% light',
                color: s?.dark == true ? Colors.indigo.shade400 : Colors.orange.shade600,
              ),
            ],
          ),
          const SectionTitle('Gas safety'),
          _Grid(
            children: [
              _Tile(
                icon: Icons.local_fire_department,
                label: 'Gas (MQ-5)',
                value: s?.gas.label ?? '--',
                color: switch (s?.gas) {
                  GasState.detected => Colors.red.shade600,
                  GasState.warming => Colors.orange.shade700,
                  _ => Colors.green.shade600,
                },
              ),
              _Tile(
                icon: s?.buzzer == true ? Icons.volume_up : Icons.volume_off,
                label: 'Buzzer',
                value: s == null ? '--' : (s.buzzer ? 'Sounding' : 'Silent'),
                color: s?.buzzer == true ? Colors.red.shade600 : scheme.outline,
              ),
            ],
          ),
          SectionTitle(
            'Recent activity',
            trailing: TextButton(onPressed: () => onOpenTab(3), child: const Text('See all')),
          ),
          Card(
            child: state.history.isEmpty
                ? const ListTile(title: Text('No activity yet'))
                : Column(children: [for (final e in state.history.take(5)) EventTile(e)]),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsScreen())),
            icon: const Icon(Icons.insights),
            label: const Text('View statistics'),
          ),
        ],
      ),
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final online = state.online;
    final color = online == true
        ? Colors.green.shade600
        : online == false
        ? Colors.orange.shade700
        : Theme.of(context).colorScheme.outline;
    final since = state.sinceLastUpdate;
    final s = state.status;
    return Card(
      child: ListTile(
        leading: Icon(online == false ? Icons.wifi_off : Icons.wifi, color: color),
        title: Text(
          online == null
              ? 'Connecting…'
              : online
              ? 'ESP8266 online'
              : 'ESP8266 disconnected',
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
        subtitle: Text(
          since == null
              ? 'Waiting for the first update from the board'
              : 'Last update ${formatAgo(since)}${s != null && online == true ? ' · Wi-Fi ${s.rssi} dBm' : ''}',
        ),
        trailing: state.commandPending
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : null,
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = c.maxWidth > 560 ? 3 : 2;
      final w = (c.maxWidth - (cols - 1) * 8) / cols;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final child in children) SizedBox(width: w, child: child)],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.detail,
    this.onTap,
  });

  final IconData icon;
  final String label, value;
  final String? detail;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(label, style: text.labelLarge, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: color),
              ),
              Text(detail ?? '', style: text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
