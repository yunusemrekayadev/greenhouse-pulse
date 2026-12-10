import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../features/telemetry/data/repositories.dart';
import '../features/telemetry/domain/telemetry.dart';

class AppConfig {
  const AppConfig(this.endpoint);
  final Uri? endpoint;

  static AppConfig fromEnvironment() {
    const mode = String.fromEnvironment('PULSE_BACKEND', defaultValue: 'demo');
    const url = String.fromEnvironment('PULSE_API_URL');
    if (mode == 'demo') return const AppConfig(null);
    final endpoint = Uri.tryParse(url.endsWith('/') ? url : '$url/');
    if (mode != 'influx' ||
        endpoint == null ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasQuery ||
        endpoint.hasFragment ||
        !(endpoint.scheme == 'https' ||
            (kDebugMode &&
                endpoint.scheme == 'http' &&
                const {
                  '127.0.0.1',
                  'localhost',
                  '10.0.2.2',
                }.contains(endpoint.host)))) {
      throw const FormatException('Invalid greenhouse endpoint');
    }
    return AppConfig(endpoint);
  }
}

final configProvider = Provider((ref) => const AppConfig(null));
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final repositoryProvider = Provider<TelemetryRepository>((ref) {
  final config = ref.watch(configProvider);
  final endpoint = config.endpoint;
  if (endpoint == null) {
    return DemoTelemetryRepository(ref.watch(clockProvider));
  }
  final client = http.Client();
  ref.onDispose(client.close);
  return ApiTelemetryRepository(endpoint, client);
});

final storeProvider = Provider<PulseStore>(
  (ref) =>
      VaultPulseStore(ref.watch(configProvider).endpoint?.toString() ?? 'demo'),
);
