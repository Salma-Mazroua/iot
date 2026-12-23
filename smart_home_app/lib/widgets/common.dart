import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';

enum Severity { info, warning, critical }

Color severityColor(BuildContext context, Severity s) => switch (s) {
  Severity.critical => Colors.red.shade600,
  Severity.warning => Colors.orange.shade700,
  Severity.info => Theme.of(context).colorScheme.primary,
};

class ActiveAlert {
  const ActiveAlert(this.icon, this.title, this.detail, this.severity);
  final IconData icon;
  final String title, detail;
  final Severity severity;
}

/// Conditions that are true right now (not past events).
List<ActiveAlert> activeAlerts(AppState state) {
  final s = state.status;
  final out = <ActiveAlert>[];
  if (state.statusLoaded && state.online == false) {
    out.add(
      ActiveAlert(
        Icons.wifi_off,
        'ESP8266 disconnected',
        s?.lastSeen == null ? 'The board has never sent data.' : 'Last data ${formatAgo(state.sinceLastUpdate!)}.',
        Severity.warning,
      ),
    );
  }
  if (s == null) return out;
  if (s.gas == GasState.detected) {
    out.add(
      const ActiveAlert(
        Icons.local_fire_department,
        'Gas detected',
        'The MQ-5 sensor detected gas. The local buzzer is sounding.',
        Severity.critical,
      ),
    );
  }
  return out;
}

int activeAlertCount(AppState state) => activeAlerts(state).length;

String formatAgo(Duration d) {
  if (d.isNegative || d.inSeconds < 2) return 'just now';
  if (d.inSeconds < 60) return '${d.inSeconds} s ago';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

String formatMinutes(int min) => '${(min ~/ 60).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';

String formatDay(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return DateFormat('EEEE, d MMM').format(t);
}

IconData eventIcon(HistoryEvent e) => switch (e.type) {
  'motion' => Icons.directions_walk,
  'led' => e.msg.contains('ON') ? Icons.lightbulb : Icons.lightbulb_outline,
  'gas' => Icons.local_fire_department,
  'mode' => Icons.tune,
  'network' => e.msg.contains('disconnected') ? Icons.wifi_off : Icons.wifi,
  _ => Icons.info_outline,
};

Color eventColor(BuildContext context, HistoryEvent e) {
  final scheme = Theme.of(context).colorScheme;
  return switch (e.type) {
    'gas' => e.msg.contains('detected') ? Colors.red.shade600 : Colors.green.shade600,
    'network' => e.msg.contains('connected to') ? Colors.green.shade600 : Colors.orange.shade700,
    'led' => Colors.amber.shade700,
    _ => scheme.primary,
  };
}

class EventTile extends StatelessWidget {
  const EventTile(this.event, {super.key, this.showDate = false});
  final HistoryEvent event;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final color = eventColor(context, event);
    final time = DateFormat(showDate ? 'd MMM, HH:mm:ss' : 'HH:mm:ss').format(event.ts);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(eventIcon(event), color: color, size: 20),
      ),
      title: Text(event.msg),
      subtitle: Text(time),
      dense: true,
    );
  }
}

class AlertCard extends StatelessWidget {
  const AlertCard(this.alert, {super.key});
  final ActiveAlert alert;

  @override
  Widget build(BuildContext context) {
    final color = severityColor(context, alert.severity);
    return Card(
      color: color.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Icon(alert.icon, color: color),
        title: Text(
          alert.title,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
        subtitle: Text(alert.detail),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Shown at the top of every screen: demo mode, Firebase errors.
class TopNotices extends StatelessWidget {
  const TopNotices({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(
      children: [
        if (state.repo.isDemo)
          Card(
            color: Theme.of(context).colorScheme.tertiaryContainer,
            child: const ListTile(
              leading: Icon(Icons.science_outlined),
              title: Text('Demo mode'),
              subtitle: Text('Showing a simulated board. Run "flutterfire configure" to connect the real one.'),
              dense: true,
            ),
          ),
        if (state.error != null)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: const Text('Problem talking to the cloud'),
              subtitle: Text(state.error!, maxLines: 3, overflow: TextOverflow.ellipsis),
              trailing: IconButton(icon: const Icon(Icons.close), onPressed: state.clearError),
              dense: true,
            ),
          ),
      ],
    );
  }
}

/// A list page with the standard padding and max width (keeps it readable on tablets and the web).
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: children),
    ),
  );
}
