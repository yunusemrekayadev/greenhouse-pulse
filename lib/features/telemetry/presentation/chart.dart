import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/telemetry.dart';
import 'formatters.dart';

class TrendChart extends StatelessWidget {
  const TrendChart(this.snapshot, this.metric, {super.key});
  final Snapshot snapshot;
  final Metric metric;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final palette = context.pulse;
    final colors = theme.colorScheme.copyWith(
      primary: palette.metric(metric),
      primaryContainer: palette.ok.withValues(alpha: .35),
      error: palette.alert,
      outlineVariant: theme.colorScheme.outlineVariant.withValues(alpha: .6),
    );
    final limit = snapshot.limit(metric);
    final runs = plotSegments(snapshot.buckets, metric);
    var low = limit.low;
    var high = limit.high;
    for (final point in runs.expand((run) => run)) {
      low = min(low, point.values.min);
      high = max(high, point.values.max);
    }
    final padding = max(1.0, (high - low) * .08);
    low = (low - padding).floorToDouble();
    high = (high + padding).ceilToDouble();
    final bucketLabels = [
      for (final index in {
        0,
        snapshot.buckets.length ~/ 2,
        snapshot.buckets.length - 1,
      })
        clockLabel(context, snapshot.buckets[index].at),
    ];
    return Semantics(
      image: true,
      label: text.trendSummary(metricLabel(text, metric), snapshot.gaps),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 36,
                  height: 154,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        decimal(context, high, digits: 0),
                        style: theme.textTheme.labelSmall,
                      ),
                      Text(
                        decimal(context, low, digits: 0),
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SizedBox(
                    height: 148,
                    child: CustomPaint(
                      key: const Key('trend-canvas'),
                      painter: _TrendPainter(
                        runs,
                        snapshot.buckets.length,
                        low,
                        high,
                        limit,
                        colors,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 36, top: 7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final label in bucketLabels)
                    Text(label, style: theme.textTheme.labelSmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(
    this.runs,
    this.slots,
    this.low,
    this.high,
    this.limit,
    this.colors,
  );
  final List<List<PlotPoint>> runs;
  final int slots;
  final double low;
  final double high;
  final Limit limit;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double value) => (high - value) / (high - low) * size.height;
    double x(int slot) => (slot + .5) / slots * size.width;
    final zone = Rect.fromLTRB(0, y(limit.high), size.width, y(limit.low));
    canvas.drawRect(
      zone,
      Paint()..color = colors.primaryContainer.withValues(alpha: .48),
    );
    final grid = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    for (var tick = 0; tick <= 4; tick++) {
      final position = size.height * tick / 4;
      canvas.drawLine(Offset(0, position), Offset(size.width, position), grid);
    }
    final trend = Paint()
      ..color = colors.primary
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final run in runs) {
      final points = Path();
      for (final (index, point) in run.indexed) {
        final values = point.values;
        final mean = Offset(x(point.slot), y(values.mean));
        final outside = values.outside(limit);
        final range = Paint()
          ..color = outside
              ? colors.error
              : colors.primary.withValues(alpha: .42)
          ..strokeWidth = 1.4;
        canvas.drawLine(
          Offset(mean.dx, y(values.max)),
          Offset(mean.dx, y(values.min)),
          range,
        );
        if (index == 0) {
          points.moveTo(mean.dx, mean.dy);
        } else {
          points.lineTo(mean.dx, mean.dy);
        }
        if (outside || run.length == 1) {
          canvas.drawCircle(
            mean,
            outside ? 3.2 : 2.2,
            Paint()..color = outside ? colors.error : colors.primary,
          );
        }
      }
      canvas.drawPath(points, trend);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) =>
      oldDelegate.runs != runs ||
      oldDelegate.low != low ||
      oldDelegate.high != high ||
      oldDelegate.colors != colors ||
      oldDelegate.limit != limit;
}
