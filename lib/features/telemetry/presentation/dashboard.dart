import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/telemetry.dart';
import 'chart.dart';
import 'controller.dart';
import 'formatters.dart';

class PulseShell extends ConsumerStatefulWidget {
  const PulseShell(this.tab, {super.key});
  final int tab;

  @override
  ConsumerState<PulseShell> createState() => _PulseShellState();
}

class _PulseShellState extends ConsumerState<PulseShell> {
  Metric _metric = Metric.temperature;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final state = ref.watch(pulseProvider);
    final controller = ref.read(pulseProvider.notifier);
    final source = ref.watch(repositoryProvider);
    final snapshot = state.snapshot;
    final connected = source.demo || state.session?.key != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          text.app,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (connected)
            IconButton(
              tooltip: text.refresh,
              onPressed: state.loading ? null : controller.refresh,
              icon: const Icon(Icons.refresh),
            ),
          IconButton(
            tooltip: text.settings,
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      bottomNavigationBar: connected
          ? NavigationBar(
              selectedIndex: widget.tab,
              onDestinationSelected: (index) =>
                  context.go(index == 0 ? '/' : '/timeline'),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.eco_outlined),
                  selectedIcon: const Icon(Icons.eco),
                  label: text.overview,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.view_timeline_outlined),
                  label: text.timeline,
                ),
              ],
            )
          : null,
      body: PageBody(
        children: [
          Text(
            widget.tab == 0 ? text.heading : text.timeline,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.8),
          ),
          if (source.demo && widget.tab == 0)
            Text(text.demo, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          if (connected) _SelectionBar(state.selection),
          if (state.loading)
            LinearProgressIndicator(semanticsLabel: text.loading),
          if (state.issue case final issue?)
            PulseNotice(
              issue == PulseIssue.unavailable
                  ? snapshot != null
                        ? text.offline
                        : text.offlineOther
                  : errorLabel(text, issue),
            ),
          if (!connected && !state.loading) ...[
            Text(text.connectInfo),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.push('/settings'),
              icon: const Icon(Icons.key_outlined),
              label: Text(text.connect),
            ),
          ],
          if (snapshot != null) ...[
            if (widget.tab == 0) ...[
              _Latest(snapshot, now: ref.read(clockProvider)()),
              const SizedBox(height: 14),
            ],
            _MetricPicker(
              metric: _metric,
              onChange: (value) => setState(() => _metric = value),
            ),
            const SizedBox(height: 12),
            if (widget.tab == 0)
              _Trend(snapshot, _metric)
            else
              ..._windows(context, snapshot),
          ],
        ],
      ),
    );
  }

  List<Widget> _windows(BuildContext context, Snapshot snapshot) {
    final text = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return [
      Text(
        text.bucket(snapshot.selection.period.minutes),
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 6),
      for (final point in snapshot.buckets.reversed)
        _BucketCard(point, snapshot, _metric),
    ];
  }
}

class _SelectionBar extends ConsumerWidget {
  const _SelectionBar(this.selection);
  final Selection selection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppLocalizations.of(context)!;
    final controller = ref.read(pulseProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: InputDecoration(
            labelText: text.sensor,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 5,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<Zone>(
              key: const Key('zone-selector'),
              value: selection.zone,
              isExpanded: true,
              items: [
                for (final zone in Zone.values)
                  DropdownMenuItem(
                    value: zone,
                    child: Text(zoneLabel(text, zone)),
                  ),
              ],
              onChanged: (zone) {
                if (zone != null) {
                  controller.select((zone: zone, period: selection.period));
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        SegmentedButton<Period>(
          showSelectedIcon: false,
          segments: [
            for (final period in Period.values)
              ButtonSegment(
                value: period,
                label: Text(periodLabel(text, period)),
              ),
          ],
          selected: {selection.period},
          onSelectionChanged: (choices) =>
              controller.select((zone: selection.zone, period: choices.single)),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _MetricPicker extends StatelessWidget {
  const _MetricPicker({required this.metric, required this.onChange});
  final Metric metric;
  final ValueChanged<Metric> onChange;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final item in Metric.values)
          ChoiceChip(
            key: ValueKey('metric-${item.name}'),
            label: Text(metricLabel(text, item)),
            selected: metric == item,
            onSelected: (_) => onChange(item),
          ),
      ],
    );
  }
}

class _Latest extends StatelessWidget {
  const _Latest(this.snapshot, {required this.now});
  final Snapshot snapshot;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final newest = snapshot.latest;
    if (newest == null) return PulseNotice(text.noReadings);
    final cards = [
      _MetricValue(
        Metric.temperature,
        newest.temperature,
        snapshot.temperatureLimit,
      ),
      _MetricValue(Metric.humidity, newest.humidity, snapshot.humidityLimit),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          text.readingAge(clockLabel(context, newest.at)),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        if (snapshot.stale(now)) PulseNotice(text.stale),
        const SizedBox(height: 7),
        LayoutBuilder(
          builder: (context, size) => size.maxWidth >= 265
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: cards.first),
                    const SizedBox(width: 10),
                    Expanded(child: cards.last),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: cards,
                ),
        ),
      ],
    );
  }
}

class _MetricValue extends StatelessWidget {
  const _MetricValue(this.metric, this.value, this.limit);
  final Metric metric;
  final double value;
  final Limit limit;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final normal = limit.contains(value);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              metric == Metric.temperature
                  ? Icons.thermostat
                  : Icons.water_drop_outlined,
              size: 21,
              color: colors.primary,
            ),
            const SizedBox(height: 4),
            Text(metricLabel(text, metric), style: theme.textTheme.labelLarge),
            Text(
              readingLabel(context, metric, value),
              key: ValueKey('latest-${metric.name}'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -.6,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              normal ? text.normal : text.outside,
              style: theme.textTheme.labelMedium?.copyWith(
                color: normal ? colors.primary : colors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Trend extends StatelessWidget {
  const _Trend(this.snapshot, this.metric);
  final Snapshot snapshot;
  final Metric metric;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final limit = snapshot.limit(metric);
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              text.trend,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              text.bucket(snapshot.selection.period.minutes),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (snapshot.gaps == snapshot.buckets.length)
              Text(text.missing)
            else
              TrendChart(snapshot, metric),
            const SizedBox(height: 9),
            Text(
              text.target(
                decimal(context, limit.low, digits: 0),
                readingLabel(context, metric, limit.high, digits: 0),
              ),
            ),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  text.missCount(snapshot.gaps),
                  key: const Key('gap-count'),
                ),
                Text(
                  text.alertCount(snapshot.outsideCount(metric)),
                  style: TextStyle(
                    color: snapshot.outsideCount(metric) > 0
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              text.lastSync(clockLabel(context, snapshot.generatedAt)),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _BucketCard extends StatelessWidget {
  const _BucketCard(this.bucket, this.snapshot, this.metric);
  final Bucket bucket;
  final Snapshot snapshot;
  final Metric metric;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final values = bucket.metric(metric);
    final outcome = values == null
        ? text.missing
        : values.outside(snapshot.limit(metric))
        ? text.outside
        : text.normal;
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              bucketLabel(context, bucket, snapshot.selection.period.minutes),
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(outcome),
            if (values != null) ...[
              Text(
                '${text.average} · ${readingLabel(context, metric, values.mean)}',
              ),
              Text(
                '${text.actualRange} · ${decimal(context, values.min)}–${readingLabel(context, metric, values.max)}',
              ),
              Text(text.samples(bucket.count)),
            ],
          ],
        ),
      ),
    );
  }
}
