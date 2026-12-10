import 'package:greenhouse_pulse/features/telemetry/domain/telemetry.dart';

class MemoryPulseStore implements PulseStore {
  PulseSession? saved;
  @override
  Future<PulseSession?> restore() async => saved;
  @override
  Future<void> save(PulseSession? session) async => saved = session;
}
