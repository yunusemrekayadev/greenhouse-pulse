import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/telemetry.dart';

class VaultPulseStore implements PulseStore {
  VaultPulseStore(String scope) : _key = 'greenhouse-pulse/v1/$scope';
  static const _vault = FlutterSecureStorage();
  final String _key;
  Future<void> _writes = Future.value();

  @override
  Future<PulseSession?> restore() async {
    final raw = await _vault.read(key: _key);
    if (raw == null) return null;
    final json = jsonObject(jsonDecode(raw));
    final key = json['key'] == null ? null : field<String>(json, 'key');
    if (key != null && !validAccessKey(key)) {
      throw const FormatException('Invalid stored key');
    }
    return (
      key: key,
      snapshot: json['snapshot'] == null
          ? null
          : Snapshot.fromJson(jsonObject(json['snapshot'])),
    );
  }

  @override
  Future<void> save(PulseSession? session) {
    final pending = _writes.then(
      (_) => session == null
          ? _vault.delete(key: _key)
          : _vault.write(
              key: _key,
              value: jsonEncode({
                'key': session.key,
                'snapshot': session.snapshot?.toJson(),
              }),
            ),
    );
    _writes = pending.catchError((Object _) {
      /* The caller handles the storage error. */
    });
    return pending;
  }
}

class ApiTelemetryRepository implements TelemetryRepository {
  const ApiTelemetryRepository(this.endpoint, this.client);
  final Uri endpoint;
  final http.Client client;

  @override
  bool get demo => false;

  @override
  Future<Result<Snapshot>> load(Selection selection, String? key) async {
    if (key == null || !validAccessKey(key)) {
      return const Failure(PulseIssue.unauthorized);
    }
    try {
      final path = endpoint
          .resolve('v1/dashboard')
          .replace(
            queryParameters: {
              'sensor': selection.zone.name,
              'range': selection.period.wire,
            },
          );
      final request = http.Request('GET', path)
        ..followRedirects = false
        ..headers['Authorization'] = 'Bearer $key';
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 11));
      if (response.statusCode == 401 || response.statusCode == 403) {
        return const Failure(PulseIssue.unauthorized);
      }
      if (response.statusCode == 400) return const Failure(PulseIssue.invalid);
      if (response.statusCode == 200) {
        final result = Snapshot.fromJson(
          jsonObject(jsonDecode(utf8.decode(response.bodyBytes))),
        );
        if (result.selection == selection) return Success(result);
      }
    } on Exception {
      // Malformed responses and transport errors preserve a usable cached view.
    }
    return const Failure(PulseIssue.unavailable);
  }
}

class DemoTelemetryRepository implements TelemetryRepository {
  DemoTelemetryRepository(this.clock);
  final DateTime Function() clock;
  bool online = true;
  @override
  bool get demo => true;

  @override
  Future<Result<Snapshot>> load(Selection selection, String? key) async =>
      online
      ? Success(demoSnapshot(selection, clock()))
      : const Failure(PulseIssue.unavailable);
}

Snapshot demoSnapshot(Selection selection, DateTime now) {
  final zone = selection.zone;
  final north = zone == Zone.north;
  final hourMs = const Duration(hours: 1).inMilliseconds;
  final width = Duration(minutes: selection.period.minutes).inMilliseconds;
  final nowMs = now.millisecondsSinceEpoch;
  final end = (nowMs ~/ width + 1) * width;
  final first = end - selection.period.hours * hourMs;
  final slots = <int, List<Reading>>{};
  const sampleInterval = 5 * 60000;
  final latestAt = nowMs ~/ sampleInterval * sampleInterval;
  Reading? latest;
  for (var at = first; at <= nowMs; at += sampleInterval) {
    final phase = (at ~/ 60000) % 360;
    if (latestAt - at > 30 * 60000 &&
        (north ? phase >= 167 && phase < 255 : phase >= 22 && phase < 105)) {
      continue;
    }
    final pulse = sin(phase / 360 * pi * 2);
    final heat = max(0, 1 - (phase - 108).abs() / 40);
    final wet = max(0, 1 - (phase - 295).abs() / 45);
    latest = Reading(
      DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
      (north ? 23.7 : 21.4) + pulse * 3.5 + heat * 6.5,
      (north ? 59 : 54) - pulse * 10 + wet * 14,
    );
    slots.putIfAbsent(at ~/ width * width, () => []).add(latest);
  }
  final buckets = [
    for (var at = first; at < end; at += width)
      _bucket(
        DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
        slots[at] ?? const [],
      ),
  ];
  return Snapshot(
    selection: selection,
    generatedAt: now.toUtc(),
    buckets: buckets,
    latest: latest,
    temperatureLimit: north ? const Limit(18, 29) : const Limit(17, 27),
    humidityLimit: north ? const Limit(48, 76) : const Limit(44, 72),
  );
}

Bucket _bucket(DateTime at, List<Reading> measurements) {
  if (measurements.isEmpty) return Bucket(at, 0, null, null);
  Aggregate summarize(double Function(Reading) get) {
    final values = measurements.map(get).toList();
    return Aggregate(
      values.reduce((a, b) => a + b) / values.length,
      values.reduce(min),
      values.reduce(max),
    );
  }

  return Bucket(
    at,
    measurements.length,
    summarize((row) => row.temperature),
    summarize((row) => row.humidity),
  );
}
