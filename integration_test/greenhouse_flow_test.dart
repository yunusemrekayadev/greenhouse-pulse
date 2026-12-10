import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenhouse_pulse/features/telemetry/presentation/formatters.dart';
import 'package:greenhouse_pulse/main.dart' as app;
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('reads a sensor, changes window and opens an explicit gap', (
    tester,
  ) async {
    await app.main();
    await tester.pumpAndSettle();
    const readKey = String.fromEnvironment('PULSE_TEST_READ_KEY');
    final connect = find.text('Connect');
    if (readKey.isNotEmpty && connect.evaluate().isNotEmpty) {
      await tester.tap(connect);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('read-access-key')), readKey);
      await tapVisible(tester, find.byKey(const Key('connect-action')));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('latest-temperature')), findsOneWidget);
    await tester.tap(find.text('12 hours'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('metric-humidity')));
    expect(find.text('30-minute windows'), findsOneWidget);
    await tester.tap(find.text('Timeline'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('No readings'));
    expect(find.text('No readings').hitTestable(), findsWidgets);
  });
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await scrollTo(tester, finder);
  await tester.tap(finder.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> scrollTo(WidgetTester tester, Finder target) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final scroll = find
      .descendant(of: find.byType(PageBody), matching: find.byType(Scrollable))
      .first;
  final visible = target.hitTestable().first;
  for (
    var tryIndex = 0;
    tryIndex < 21 && visible.evaluate().isEmpty;
    tryIndex++
  ) {
    await tester.drag(scroll, const Offset(0, -110));
    await tester.pumpAndSettle();
  }
  expect(visible, findsOneWidget);
}
