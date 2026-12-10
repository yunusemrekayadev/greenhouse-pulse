import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenhouse_pulse/core/services.dart';
import 'package:greenhouse_pulse/features/telemetry/data/repositories.dart';
import 'package:greenhouse_pulse/features/telemetry/domain/telemetry.dart';
import 'package:greenhouse_pulse/features/telemetry/presentation/controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/memory_store.dart';

final fixed = DateTime.utc(2026, 12, 10, 12, 14);
final key = List.filled(64, 'a').join();

void main() {
  test('uses observed extremes to flag an excursion while the mean stays near target', () {
    const band = Limit(18, 29);
    const observed = Aggregate(24, 18, 30);
    expect(band.contains(observed.mean), isTrue);
    expect(observed.outside(band), isTrue);
    expect(const Aggregate(25, 18, 29).outside(band), isFalse);
  });

  test(
    'keeps missing windows as nulls and never connects a line across a gap',
    () {
      final snapshot = demoSnapshot(defaultSelection, fixed);
      final segments = plotSegments(snapshot.buckets, Metric.temperature);
      expect(snapshot.buckets, hasLength(24));
      expect(snapshot.gaps, greaterThan(0));
      expect(segments, hasLength(greaterThan(1)));
      for (final points in segments) {
        for (var i = 1; i < points.length; i++) {
          expect(points[i].slot - points[i - 1].slot, 1);
        }
      }
      final restored = Snapshot.fromJson(
        jsonObject(jsonDecode(jsonEncode(snapshot.toJson()))),
      );
      expect(restored.gaps, snapshot.gaps);
      expect(
        restored.buckets
            .where((bucket) => bucket.count == 0)
            .every((bucket) => bucket.temperature == null),
        isTrue,
      );
      expect(restored.stale(fixed), isFalse);
      expect(restored.stale(fixed.add(const Duration(minutes: 30))), isTrue);
    },
  );

  test('rejects omitted time slots and invalid coverage', () {
    final snapshot = demoSnapshot(defaultSelection, fixed);
    expect(
      () => Snapshot.fromJson({
        ...snapshot.toJson(),
        'buckets': snapshot.buckets
            .skip(1)
            .map((bucket) => bucket.toJson())
            .toList(),
      }),
      throwsFormatException,
    );
    expect(
      () => Aggregate.fromJson({'mean': 11.1, 'min': 12, 'max': 15}),
      throwsFormatException,
    );
    expect(
      () => Bucket.fromJson({
        'at': 0,
        'count': 0,
        'temperature': {'mean': 0},
      }),
      throwsFormatException,
    );
  });

  test('uses scoped HTTP query parameters and a bearer header and rejects other views', () async {
    final requested = (zone: Zone.south, period: Period.day);
    final response = demoSnapshot(requested, fixed).toJson();
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/dashboard');
      expect(request.url.queryParameters['sensor'], 'south');
      expect(request.url.queryParameters['range'], '24h');
      expect(request.headers['authorization'], 'Bearer $key');
      expect(request.url.query, isNot(contains(key)));
      return http.Response(jsonEncode(response), 200);
    });
    addTearDown(client.close);
    final repo = ApiTelemetryRepository(
      Uri.parse('https://example.test/api/'),
      client,
    );
    final result = await repo.load(requested, key) as Success<Snapshot>;
    expect(result.value.selection, requested);
    expect(await repo.load(requested, null), isA<Failure<Snapshot>>());
  });

  test(
    'offline views show only the matching encrypted snapshot after restart',
    () async {
      final store = MemoryPulseStore();
      final demo = DemoTelemetryRepository(() => fixed);
      final first = _container(store, demo);
      first.read(pulseProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      first.dispose();
      expect(store.saved?.snapshot?.selection, defaultSelection);

      demo.online = false;
      final second = _container(store, demo);
      addTearDown(second.dispose);
      final controller = second.read(pulseProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(second.read(pulseProvider).cached, isTrue);
      expect(second.read(pulseProvider).snapshot, isNotNull);
      await controller.select((zone: Zone.south, period: Period.six));
      expect(second.read(pulseProvider).snapshot, isNull);
      await controller.select(defaultSelection);
      expect(second.read(pulseProvider).snapshot?.selection, defaultSelection);
    },
  );

  test('a slower sensor response cannot replace a newer selection', () async {
    final repo = _SlowRepository();
    final container = _container(MemoryPulseStore(), repo);
    addTearDown(container.dispose);
    final controller = container.read(pulseProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    const south = (zone: Zone.south, period: Period.day);
    await controller.select(south);
    repo.old.complete(Success(demoSnapshot(defaultSelection, fixed)));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(pulseProvider).snapshot?.selection, south);
  });

  test('verifies a read key, keeps it protected, and clears it on server revocation', () async {
    var allowed = true;
    final client = MockClient(
      (request) async => allowed
          ? http.Response(
              jsonEncode(demoSnapshot(defaultSelection, fixed).toJson()),
              200,
            )
          : http.Response('{"code":"unauthorized"}', 401),
    );
    addTearDown(client.close);
    final store = MemoryPulseStore();
    final container = _container(
      store,
      ApiTelemetryRepository(Uri.parse('https://example.test/'), client),
    );
    addTearDown(container.dispose);
    final controller = container.read(pulseProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await controller.connect('bad-key');
    expect(container.read(pulseProvider).issue, PulseIssue.invalid);
    expect(store.saved, isNull);
    await controller.connect(key);
    expect(store.saved?.key, key);
    allowed = false;
    await controller.refresh();
    expect(container.read(pulseProvider).issue, PulseIssue.unauthorized);
    expect(store.saved, isNull);
  });
}

ProviderContainer _container(
  PulseStore store,
  TelemetryRepository repository,
) => ProviderContainer(
  overrides: [
    storeProvider.overrideWithValue(store),
    repositoryProvider.overrideWithValue(repository),
  ],
);

class _SlowRepository implements TelemetryRepository {
  final old = Completer<Result<Snapshot>>();
  @override
  bool get demo => true;
  @override
  Future<Result<Snapshot>> load(Selection selection, String? key) async =>
      selection.zone == Zone.north
      ? old.future
      : Success(demoSnapshot(selection, fixed));
}
