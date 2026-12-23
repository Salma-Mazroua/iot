import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets/common.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const _filters = <String, Set<String>?>{
    'All': null,
    'Motion': {'motion'},
    'Lights': {'led'},
    'Gas': {'gas'},
    'Mode': {'mode'},
    'System': {'network'},
  };
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final types = _filters[_filter];
    final events = state.history.where((e) => types == null || types.contains(e.type)).toList();

    // Group by day, newest first.
    final rows = <Widget>[];
    String? day;
    for (final HistoryEvent e in events) {
      final d = formatDay(e.ts);
      if (d != day) {
        day = d;
        rows.add(SectionTitle(d));
      }
      rows.add(Card(margin: const EdgeInsets.only(bottom: 4), child: EventTile(e)));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Activity History')),
      body: PageList(
        children: [
          const TopNotices(),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in _filters.keys)
                ChoiceChip(label: Text(f), selected: f == _filter, onSelected: (_) => setState(() => _filter = f)),
            ],
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Nothing recorded yet')),
            ),
          ...rows,
          if (events.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Showing the last ${state.history.length} events',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
