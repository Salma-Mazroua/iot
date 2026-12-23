import 'dart:async';
import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets/common.dart';

enum StatsRange {
  h6('6 h', Duration(hours: 6), Duration(minutes: 15), 'HH:mm'),
  h24('24 h', Duration(hours: 24), Duration(hours: 1), 'HH:mm'),
  d7('7 days', Duration(days: 7), Duration(hours: 6), 'E HH');

  const StatsRange(this.label, this.span, this.bucket, this.axisFormat);
  final String label;
  final Duration span, bucket;
  final String axisFormat;
}

/// Statistics built from /smartHome/readings (one sample per minute from the board).
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsRange _range = StatsRange.h24;
  StreamSubscription<List<Reading>>? _sub;
  List<Reading>? _readings;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sub ??= _listen();
  }

  StreamSubscription<List<Reading>> _listen() =>
      AppScope.of(context).repo
          .watchReadings(_range.span)
          .listen((r) => setState(() => _readings = r), onError: (Object e) => setState(() => _error = e));

  void _setRange(StatsRange r) {
    _sub?.cancel();
    setState(() {
      _range = r;
      _readings = null;
    });
    _sub = _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final readings = _readings;
    final gasEvents = state.history
        .where(
          (e) =>
              e.type == 'gas' &&
              e.msg.contains('detected') &&
              e.ts.isAfter(state.repo.serverNow().subtract(_range.span)),
        )
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('Statistics')),
      body: PageList(
        children: [
          SegmentedButton<StatsRange>(
            segments: [for (final r in StatsRange.values) ButtonSegment(value: r, label: Text(r.label))],
            selected: {_range},
            onSelectionChanged: (s) => _setRange(s.first),
          ),
          const SizedBox(height: 8),
          if (_error != null)
            Card(
              child: ListTile(leading: const Icon(Icons.error_outline), title: Text('Could not load data: $_error')),
            )
          else if (readings == null)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (readings.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.hourglass_empty),
                title: Text('No readings yet'),
                subtitle: Text('The board saves one sample per minute. Come back in a few minutes.'),
              ),
            )
          else
            ..._content(context, readings, gasEvents),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, List<Reading> readings, int gasEvents) {
    final lights = readings.map((r) => r.lightPct).whereType<int>().toList();
    final n = readings.length;
    final motions = readings.fold<int>(0, (s, r) => s + r.motions);
    final led1Pct = readings.where((r) => r.led1).length * 100 / n;
    final led2Pct = readings.where((r) => r.led2).length * 100 / n;
    final buckets = _bucketize(readings);
    final fmt = DateFormat(_range.axisFormat);

    return [
      const SectionTitle('Summary'),
      LayoutBuilder(
        builder: (context, c) {
          final cols = c.maxWidth > 560 ? 3 : 2;
          final w = (c.maxWidth - (cols - 1) * 8) / cols;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tile in <_Stat>[
                _Stat(
                  'Avg brightness',
                  lights.isEmpty ? '--' : '${(lights.reduce((a, b) => a + b) / lights.length).round()} %',
                ),
                _Stat('Motion events', '$motions'),
                _Stat('LED 1 on', '${led1Pct.toStringAsFixed(0)} % of the time'),
                _Stat('LED 2 on', '${led2Pct.toStringAsFixed(0)} % of the time'),
                _Stat('Gas alarms', '$gasEvents'),
                _Stat('Samples', '$n from the board'),
              ])
                SizedBox(width: w, child: tile),
            ],
          );
        },
      ),
      const SectionTitle('Room brightness (%)'),
      _ChartCard(
        child: _lineChart(context, buckets, (b) => b.avgLight, Colors.amber.shade700, fmt, fixedMax: 100, minFloor: 0),
      ),
      const SectionTitle('Motion events'),
      _ChartCard(child: _motionChart(context, buckets, fmt)),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          '${readings.length} samples, grouped every ${_bucketLabel()}.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ];
  }

  String _bucketLabel() {
    final b = _range.bucket;
    return b.inHours >= 1 ? '${b.inHours} h' : '${b.inMinutes} min';
  }

  List<_Bucket> _bucketize(List<Reading> readings) {
    final bucketMs = _range.bucket.inMilliseconds;
    final end = AppScope.of(context).repo.serverNow();
    final startMs = (end.subtract(_range.span).millisecondsSinceEpoch ~/ bucketMs) * bucketMs;
    final count = (end.millisecondsSinceEpoch - startMs) ~/ bucketMs + 1;
    final buckets = List.generate(count, (i) => _Bucket(DateTime.fromMillisecondsSinceEpoch(startMs + i * bucketMs)));
    for (final r in readings) {
      final i = (r.ts.millisecondsSinceEpoch - startMs) ~/ bucketMs;
      if (i >= 0 && i < count) buckets[i].add(r);
    }
    return buckets;
  }

  FlTitlesData _titles(List<_Bucket> buckets, DateFormat fmt, {double? leftInterval}) {
    final step = max(1, (buckets.length / 4).ceil());
    return FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 36,
          interval: leftInterval,
          getTitlesWidget: (v, meta) => SideTitleWidget(
            meta: meta,
            child: Text(meta.formattedValue, style: const TextStyle(fontSize: 11)),
          ),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 26,
          interval: 1,
          getTitlesWidget: (v, meta) {
            final i = v.round();
            if (v != i || i % step != 0 || i >= buckets.length) return const SizedBox.shrink();
            return SideTitleWidget(
              meta: meta,
              child: Text(fmt.format(buckets[i].start), style: const TextStyle(fontSize: 11)),
            );
          },
        ),
      ),
    );
  }

  Widget _lineChart(
    BuildContext context,
    List<_Bucket> buckets,
    double? Function(_Bucket) value,
    Color color,
    DateFormat fmt, {
    double? fixedMax,
    double? minFloor,
  }) {
    final spots = <FlSpot>[
      for (var i = 0; i < buckets.length; i++)
        if (value(buckets[i]) case final v?) FlSpot(i.toDouble(), v) else FlSpot.nullSpot,
    ];
    final values = spots.where((s) => !s.isNull()).map((s) => s.y).toList();
    if (values.isEmpty) return const Center(child: Text('No data in this range'));
    final lo = values.reduce(min), hi = values.reduce(max);
    final pad = max(1.0, (hi - lo) * 0.2);
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (buckets.length - 1).toDouble(),
        minY: max(minFloor ?? double.negativeInfinity, (lo - pad).floorToDouble()),
        maxY: fixedMax ?? (hi + pad).ceilToDouble(),
        titlesData: _titles(buckets, fmt),
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  '${fmt.format(buckets[s.x.round()].start)}\n${s.y.toStringAsFixed(1)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.12)),
          ),
        ],
      ),
    );
  }

  Widget _motionChart(BuildContext context, List<_Bucket> buckets, DateFormat fmt) {
    final top = buckets.fold<int>(0, (m, b) => max(m, b.motions));
    final color = Theme.of(context).colorScheme.primary;
    return BarChart(
      BarChartData(
        maxY: max(4, top * 1.2).ceilToDouble(),
        titlesData: _titles(buckets, fmt),
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) => BarTooltipItem(
              '${fmt.format(buckets[group.x].start)}\n${rod.toY.round()} motions',
              const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < buckets.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: buckets[i].motions.toDouble(),
                  color: color,
                  width: max(2, 220 / buckets.length),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Bucket {
  _Bucket(this.start);
  final DateTime start;
  double _lightSum = 0;
  int _lightN = 0, motions = 0;

  void add(Reading r) {
    if (r.lightPct != null) {
      _lightSum += r.lightPct!;
      _lightN++;
    }
    motions += r.motions;
  }

  double? get avgLight => _lightN == 0 ? null : _lightSum / _lightN;
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.labelMedium),
            const SizedBox(height: 4),
            Text(value, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
      child: SizedBox(height: 200, child: child),
    ),
  );
}
