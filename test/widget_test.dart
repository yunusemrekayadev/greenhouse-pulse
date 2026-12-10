import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenhouse_pulse/core/preferences.dart';
import 'package:greenhouse_pulse/core/services.dart';
import 'package:greenhouse_pulse/main.dart';

import 'support/memory_store.dart';

Future<void> _mount(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(460, 980));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(MemoryPulseStore()),
        clockProvider.overrideWithValue(
          () => DateTime.utc(2026, 12, 10, 12, 14),
        ),
        preferencesStoreProvider.overrideWithValue((key, value) async {}),
      ],
      child: const GreenhouseApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'changes zone, range and metric and reads a window in the timeline',
    (tester) async {
      await _mount(tester);
      expect(find.text('Greenhouse climate'), findsOneWidget);
      await tester.tap(find.byKey(const Key('zone-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('South greenhouse').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('24 hours'));
      await tester.pumpAndSettle();
      final humidity = find.byKey(const Key('metric-humidity'));
      await tester.tap(humidity);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(humidity).selected, isTrue);
      expect(find.byKey(const Key('trend-canvas')), findsOneWidget);
      expect(find.text('60-minute windows'), findsOneWidget);
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Min–max'), findsWidgets);
    },
  );

  testWidgets(
    'persists language and dark theme and identifies cached data offline',
    (tester) async {
      await _mount(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark').last);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Settings'))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Türkçe').last);
      await tester.pumpAndSettle();
      expect(find.text('Ayarlar'), findsOneWidget);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Sera iklimi'), findsOneWidget);
      expect(
        find.text('Bu görünüm için son kaydedilen ölçümler gösteriliyor.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('latest-temperature')), findsOneWidget);
    },
  );
}
