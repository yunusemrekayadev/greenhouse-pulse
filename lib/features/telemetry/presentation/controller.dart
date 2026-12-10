import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services.dart';
import '../data/repositories.dart';
import '../domain/telemetry.dart';

final pulseProvider = NotifierProvider<PulseController, PulseState>(
  PulseController.new,
);

class PulseState {
  const PulseState({
    this.selection = defaultSelection,
    this.session,
    this.loading = false,
    this.cached = false,
    this.issue,
  });
  final Selection selection;
  final PulseSession? session;
  final bool loading;
  final bool cached;
  final PulseIssue? issue;

  Snapshot? get snapshot =>
      session?.snapshot?.selection == selection ? session?.snapshot : null;
}

class PulseController extends Notifier<PulseState> {
  late TelemetryRepository _repository;
  late PulseStore _store;
  int _request = 0;
  bool _booting = true;
  bool _editing = false;
  bool get demo => _repository.demo;
  bool get demoOffline => switch (_repository) {
    DemoTelemetryRepository(online: false) => true,
    _ => false,
  };

  @override
  PulseState build() {
    _repository = ref.watch(repositoryProvider);
    _store = ref.watch(storeProvider);
    unawaited(Future<void>.microtask(_restore));
    return const PulseState(loading: true);
  }

  Future<void> _restore() async {
    PulseSession? session;
    try {
      session = await _store.restore();
    } on Exception {
      _booting = false;
      if (ref.mounted) state = const PulseState(issue: PulseIssue.storage);
      return;
    }
    if (!ref.mounted) return;
    _booting = false;
    state = PulseState(
      selection: session?.snapshot?.selection ?? defaultSelection,
      session: session,
      cached: session?.snapshot != null,
    );
    await refresh();
  }

  Future<void> refresh() async {
    if (_booting ||
        _editing ||
        state.loading ||
        (!demo && state.session?.key == null)) {
      return;
    }
    await select(state.selection);
  }

  Future<void> select(Selection selected) async {
    if (_booting || _editing || (!demo && state.session?.key == null)) return;
    final request = ++_request;
    final previous = state.session;
    state = PulseState(
      selection: selected,
      session: previous,
      loading: true,
      cached: previous?.snapshot != null,
    );
    final result = await _repository.load(selected, previous?.key);
    if (!ref.mounted || request != _request) return;
    switch (result) {
      case Success(:final value):
        final saved = (key: previous?.key, snapshot: value);
        state = PulseState(selection: selected, session: saved);
        if (!await _persist(saved) && ref.mounted && request == _request) {
          state = PulseState(
            selection: selected,
            session: saved,
            issue: PulseIssue.storage,
          );
        }
      case Failure(issue: PulseIssue.unauthorized):
        await _clear(issue: PulseIssue.unauthorized);
      case Failure(:final issue):
        state = PulseState(
          selection: selected,
          session: previous,
          cached: previous?.snapshot != null,
          issue: issue,
        );
    }
  }

  Future<void> connect(String raw) async {
    if (_booting || _editing || demo) return;
    final token = raw.trim();
    final selected = state.selection;
    final previous = state.session;
    if (!validAccessKey(token)) {
      state = PulseState(
        selection: selected,
        session: previous,
        issue: PulseIssue.invalid,
      );
      return;
    }
    _request++;
    _editing = true;
    state = PulseState(selection: selected, session: previous, loading: true);
    final result = await _repository.load(selected, token);
    if (!ref.mounted) return;
    switch (result) {
      case Success(:final value):
        final verified = (key: token, snapshot: value);
        final saved = await _persist(verified);
        if (ref.mounted) {
          state = PulseState(
            selection: selected,
            session: saved ? verified : previous,
            issue: saved ? null : PulseIssue.storage,
          );
        }
      case Failure(:final issue):
        state = PulseState(
          selection: selected,
          session: previous,
          issue: issue,
        );
    }
    _editing = false;
  }

  Future<void> disconnect() async {
    if (!_editing && !demo) await _clear();
  }

  Future<void> _clear({PulseIssue? issue}) async {
    _request++;
    _editing = true;
    state = const PulseState(loading: true);
    final saved = await _persist(null);
    if (ref.mounted) {
      state = PulseState(issue: saved ? issue : PulseIssue.storage);
    }
    _editing = false;
  }

  Future<void> simulateOffline(bool value) async {
    if (_repository case final DemoTelemetryRepository demo) {
      demo.online = !value;
      await select(state.selection);
    }
  }

  Future<bool> _persist(PulseSession? session) async {
    try {
      await _store.save(session);
      return true;
    } on Exception {
      return false;
    }
  }
}
