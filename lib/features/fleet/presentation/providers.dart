import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/runtime.dart';
import '../domain/fleet.dart';

final fleetRuntimeProvider = Provider<FleetRuntime>(
  (_) => throw StateError('Missing fleet runtime.'),
);
final fleetProvider = NotifierProvider<FleetController, FleetState>(
  FleetController.new,
);
final vehicleFilterProvider = NotifierProvider<VehicleFilter, String?>(
  VehicleFilter.new,
);

class VehicleFilter extends Notifier<String?> {
  @override
  String? build() => null;
  void select(String? value) => state = value;
}

class FleetState {
  const FleetState({
    this.snapshot,
    this.busy = false,
    this.started = false,
    this.key,
    this.demo = false,
    this.cacheOnly = false,
    this.online = true,
    this.issue,
  });
  final FleetSnapshot? snapshot;
  final bool busy;
  final bool started;
  final String? key;
  final bool demo;
  final bool cacheOnly;
  final bool online;
  final FleetIssue? issue;
  bool get connected => demo || key != null;

  FleetState update({
    FleetSnapshot? snapshot,
    bool? busy,
    bool? started,
    String? key,
    bool clearKey = false,
    bool? cacheOnly,
    bool? online,
    FleetIssue? issue,
  }) => FleetState(
    snapshot: snapshot ?? this.snapshot,
    busy: busy ?? this.busy,
    started: started ?? this.started,
    key: clearKey ? null : key ?? this.key,
    demo: demo,
    cacheOnly: cacheOnly ?? this.cacheOnly,
    online: online ?? this.online,
    issue: issue,
  );
}

class FleetController extends Notifier<FleetState> {
  FleetRuntime get _runtime => ref.read(fleetRuntimeProvider);
  Timer? _timer;

  @override
  FleetState build() {
    ref.onDispose(() => _timer?.cancel());
    return FleetState(demo: _runtime.gateway.demo);
  }

  Future<void> start() async {
    if (state.started || state.busy) return;
    state = state.update(busy: true);
    FleetSnapshot? cached;
    String? key;
    FleetIssue? issue;
    try {
      cached = await _runtime.cache.load();
    } on Exception {
      issue = FleetIssue.storage;
    }
    try {
      key = await _runtime.cache.readKey();
    } on Exception {
      issue = FleetIssue.storage;
    }
    if (!ref.mounted) return;
    _runtime.restore?.call(cached);
    state = state.update(
      snapshot: cached,
      key: key,
      busy: false,
      started: true,
      cacheOnly: cached != null,
      issue: issue,
    );
    _timer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (ref.mounted && state.connected && state.online && !state.demo) {
        unawaited(refresh());
      }
    });
    if (state.connected) await refresh();
  }

  Future<void> refresh() async {
    if (state.busy || !state.connected || !state.online) return;
    state = state.update(busy: true);
    final result = await _runtime.gateway.overview(state.key);
    if (ref.mounted) await _apply(result);
  }

  Future<void> _apply(Result<FleetSnapshot> result) async {
    switch (result) {
      case Err(:final issue):
        state = state.update(
          busy: false,
          cacheOnly: state.snapshot != null,
          issue: issue,
        );
      case Ok(:final value):
        state = state.update(snapshot: value, cacheOnly: false);
        var stored = true;
        try {
          await _runtime.cache.save(value);
        } on Exception {
          stored = false;
        }
        if (ref.mounted) {
          state = state.update(
            busy: false,
            issue: stored ? null : FleetIssue.storage,
          );
        }
    }
  }

  Future<Result<void>> connect(String key) async {
    if (!validAccessKey(key)) return const Err(FleetIssue.unauthorized);
    if (state.busy) return const Err(FleetIssue.unavailable);
    state = state.update(busy: true);
    final verified = await _runtime.gateway.connect(key);
    if (!ref.mounted) return verified;
    if (verified is Err<void>) {
      state = state.update(busy: false);
      return verified;
    }
    try {
      await _runtime.cache.saveKey(key);
    } on Exception {
      if (ref.mounted) state = state.update(busy: false);
      return const Err(FleetIssue.storage);
    }
    if (ref.mounted) {
      state = state.update(key: key, busy: false);
      await refresh();
    }
    return const Ok(null);
  }

  Future<Result<void>> disconnect() async {
    if (state.busy) return const Err(FleetIssue.unavailable);
    state = state.update(busy: true);
    try {
      await _runtime.cache.saveKey(null);
    } on Exception {
      if (ref.mounted) state = state.update(busy: false);
      return const Err(FleetIssue.storage);
    }
    if (ref.mounted) {
      state = state.update(
        busy: false,
        clearKey: true,
        cacheOnly: state.snapshot != null,
      );
    }
    return const Ok(null);
  }

  Future<void> replay() async {
    final advance = _runtime.replay;
    if (advance == null || state.busy || !state.online) return;
    state = state.update(busy: true);
    await _apply(advance());
  }

  Future<void> demoOnline(bool online) async {
    if (!state.demo || state.busy) return;
    _runtime.setOnline?.call(online);
    state = state.update(
      online: online,
      cacheOnly: !online && state.snapshot != null,
    );
    if (online) await refresh();
  }
}
