import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services.dart';
import '../../../core/theme.dart';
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
        titleSpacing: 16,
        title: Row(
          children: [
            const PulseMark(),
            const SizedBox(width: 10),
            Flexible(child: Text(text.app, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          if (connected)
            IconButton(
              tooltip: text.refresh,
              onPressed: state.loading ? null : controller.refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
          IconButton(
            tooltip: text.settings,
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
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
                  selectedIcon: const Icon(Icons.view_timeline),
                  label: text.timeline,
                ),
              ],
            )
          : null,
      body: PageBody(
        children: [
          if (widget.tab == 0)
            _Hero(demo: source.demo, selection: state.selection)
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                text.timeline,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
          if (connected) _SelectionBar(state.selection),
          if (state.loading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(semanticsLabel: text.loading),
              ),
            ),
          if (state.issue case final issue?)
            PulseNotice(
              issue == PulseIssue.unavailable
                  ? snapshot != null
                        ? text.offline
                        : text.offlineOther
                  : errorLabel(text, issue),
            ),
          if (!connected && !state.loading) ...[
            Text(
              text.connectInfo,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => context.push('/settings'),
              icon: const Icon(Icons.key_outlined),
              label: Text(text.connect),
            ),
          ],
          if (snapshot != null) ...[
            if (widget.tab == 0) ...[
              _Latest(snapshot, now: ref.read(clockProvider)()),
              const SizedBox(height: 16),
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
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
        child: Text(
          text.bucket(snapshot.selection.period.minutes),
          style: theme.textTheme.titleMedium,
        ),
      ),
      for (final point in snapshot.buckets.reversed)
        _BucketCard(point, snapshot, _metric),
    ];
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.demo, required this.selection});
  final bool demo;
  final Selection selection;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final palette = context.pulse;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: palette.hero,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -24,
            bottom: -30,
            child: Icon(
              Icons.spa_outlined,
              size: 140,
              color: palette.onHero.withValues(alpha: 0.1),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text.heading,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: palette.onHero,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  zoneLabel(text, selection.zone),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: palette.onHeroMuted,
                  ),
                ),
                if (demo) ...[
                  const SizedBox(height: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sensors_rounded,
                            size: 16,
                            color: palette.onAccent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            text.demo,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: palette.onAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectionBar extends ConsumerWidget {
  const _SelectionBar(this.selection);
  final Selection selection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppLocalizations.of(context)!;
    final controller = ref.read(pulseProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InputDecorator(
            decoration: InputDecoration(
              labelText: text.sensor,
              prefixIcon: const Icon(Icons.sensors_rounded),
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
                borderRadius: BorderRadius.circular(16),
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
          const SizedBox(height: 10),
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
            onSelectionChanged: (choices) => controller.select((
              zone: selection.zone,
              period: choices.single,
            )),
          ),
        ],
      ),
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
      runSpacing: 6,
      children: [
        for (final item in Metric.values)
          ChoiceChip(
            key: ValueKey('metric-${item.name}'),
            avatar: Icon(
              metricIcon(item),
              size: 18,
              color: context.pulse.metric(item),
            ),
            showCheckmark: false,
            label: Text(metricLabel(text, item)),
            selected: metric == item,
            onSelected: (_) => onChange(item),
          ),
      ],
    );
  }
}

IconData metricIcon(Metric metric) => switch (metric) {
  Metric.temperature => Icons.thermostat_rounded,
  Metric.humidity => Icons.water_drop_outlined,
};

class _Latest extends StatelessWidget {
  const _Latest(this.snapshot, {required this.now});
  final Snapshot snapshot;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(text.latest, style: theme.textTheme.titleMedium),
              ),
              Icon(
                Icons.schedule_rounded,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  text.readingAge(clockLabel(context, newest.at)),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (snapshot.stale(now)) PulseNotice(text.stale),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, size) => size.maxWidth >= 265
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards.first),
                      const SizedBox(width: 12),
                      Expanded(child: cards.last),
                    ],
                  ),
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
    final palette = context.pulse;
    final tint = palette.metric(metric);
    final normal = limit.contains(value);
    final status = normal ? palette.ok : palette.alert;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(metricIcon(metric), size: 21, color: tint),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    metricLabel(text, metric),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              readingLabel(context, metric, value),
              key: ValueKey('latest-${metric.name}'),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: status.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      normal
                          ? Icons.check_circle_rounded
                          : Icons.warning_amber_rounded,
                      size: 14,
                      color: status,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        normal ? text.normal : text.outside,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: status,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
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
    final palette = context.pulse;
    final alerts = snapshot.outsideCount(metric);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.show_chart_rounded,
                  color: palette.metric(metric),
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(text.trend, style: theme.textTheme.titleLarge),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              text.bucket(snapshot.selection.period.minutes),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            if (snapshot.gaps == snapshot.buckets.length)
              Text(text.missing)
            else
              TrendChart(snapshot, metric),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Stat(
                  icon: Icons.track_changes_rounded,
                  label: text.target(
                    decimal(context, limit.low, digits: 0),
                    readingLabel(context, metric, limit.high, digits: 0),
                  ),
                  color: palette.ok,
                ),
                _Stat(
                  key: const Key('gap-count'),
                  icon: Icons.signal_wifi_bad_rounded,
                  label: text.missCount(snapshot.gaps),
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                _Stat(
                  icon: Icons.warning_amber_rounded,
                  label: text.alertCount(alerts),
                  color: alerts > 0
                      ? palette.alert
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              text.lastSync(clockLabel(context, snapshot.generatedAt)),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.color,
    super.key,
  });
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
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
    final theme = Theme.of(context);
    final palette = context.pulse;
    final values = bucket.metric(metric);
    final outside = values?.outside(snapshot.limit(metric)) ?? false;
    final outcome = values == null
        ? text.missing
        : outside
        ? text.outside
        : text.normal;
    final status = values == null
        ? theme.colorScheme.onSurfaceVariant
        : outside
        ? palette.alert
        : palette.ok;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: status.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                values == null
                    ? Icons.signal_wifi_bad_rounded
                    : outside
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline_rounded,
                color: status,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bucketLabel(
                      context,
                      bucket,
                      snapshot.selection.period.minutes,
                    ),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    outcome,
                    style: theme.textTheme.labelLarge?.copyWith(color: status),
                  ),
                  if (values != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${text.average} · ${readingLabel(context, metric, values.mean)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    Text(
                      '${text.actualRange} · ${decimal(context, values.min)}–${readingLabel(context, metric, values.max)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    Text(
                      text.samples(bucket.count),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The app mark: a sprouting leaf on the greenhouse gradient.
class PulseMark extends StatelessWidget {
  const PulseMark({this.size = 34, super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.pulse;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: palette.hero,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(Icons.spa_rounded, color: palette.accent, size: size * 0.58),
    );
  }
}
