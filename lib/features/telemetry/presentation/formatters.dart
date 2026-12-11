import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/telemetry.dart';

String zoneLabel(AppLocalizations text, Zone zone) =>
    zone == Zone.north ? text.north : text.south;
String metricLabel(AppLocalizations text, Metric metric) =>
    metric == Metric.temperature ? text.temperature : text.humidity;
String periodLabel(AppLocalizations text, Period period) => switch (period) {
  Period.six => text.six,
  Period.twelve => text.twelve,
  Period.day => text.day,
};

String errorLabel(AppLocalizations text, PulseIssue issue) => switch (issue) {
  PulseIssue.unavailable => text.unavailable,
  PulseIssue.unauthorized => text.unauthorized,
  PulseIssue.invalid => text.invalid,
  PulseIssue.storage => text.storage,
};

String unitLabel(Metric metric) => metric == Metric.temperature ? '°C' : '%';

String decimal(BuildContext context, double value, {int digits = 1}) =>
    NumberFormat.decimalPatternDigits(
      locale: Localizations.localeOf(context).languageCode,
      decimalDigits: digits,
    ).format(value);

String readingLabel(
  BuildContext context,
  Metric metric,
  double value, {
  int digits = 1,
}) => '${decimal(context, value, digits: digits)} ${unitLabel(metric)}';

String clockLabel(BuildContext context, DateTime instant) =>
    DateFormat.Hm(Localizations.localeOf(context).languageCode)
        .format(instant.toLocal());

String bucketLabel(BuildContext context, Bucket window, int resolution) =>
    '${clockLabel(context, window.at)}–${clockLabel(context, window.at.add(Duration(minutes: resolution)))}';

class PageBody extends StatelessWidget {
  const PageBody({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          children: children,
        ),
      ),
    ),
  );
}

class PulseNotice extends StatelessWidget {
  const PulseNotice(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: colors.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: colors.onSecondaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

BackButton routeBack(BuildContext context, VoidCallback fallback) => BackButton(
  onPressed: () {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      fallback();
    }
  },
);
