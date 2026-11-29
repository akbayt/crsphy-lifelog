import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:path/path.dart' as p;

import 'event_store.dart';
import 'platform_bridge.dart';

/// Records device telemetry while the app runs: active time, battery, and
/// network. Source "device" in the event format.
class Collectors {
  Collectors(this.store, this.appDir);

  final EventStore store;
  final Directory appDir;
  final _battery = Battery();
  final _connectivity = Connectivity();
  final _subscriptions = <StreamSubscription>[];
  final _timers = <Timer>[];

  static const _source = 'device';

  Future<void> start() async {
    await store.record(_source, 'app_start');
    await _sampleBattery();
    await _sampleNetwork();
    _timers.add(
      Timer.periodic(const Duration(minutes: 5), (_) {
        _sampleBattery();
        _sampleNetwork();
      }),
    );
    _subscriptions.add(
      _connectivity.onConnectivityChanged.listen(_recordNetwork),
    );

    if (Platform.isMacOS) {
      await _sampleIdle();
      _timers.add(
        Timer.periodic(const Duration(minutes: 1), (_) => _sampleIdle()),
      );
      _subscriptions.add(
        PlatformBridge.systemEvents().listen((e) {
          store.record(
            _source,
            e['type'] as String,
            start: DateTime.fromMillisecondsSinceEpoch(e['t'] as int),
          );
        }),
      );
    }
    if (Platform.isAndroid) {
      await pullScreenEvents();
      _timers.add(
        Timer.periodic(const Duration(minutes: 5), (_) => pullScreenEvents()),
      );
    }
  }

  void stop() {
    for (final t in _timers) {
      t.cancel();
    }
    for (final s in _subscriptions) {
      s.cancel();
    }
  }

  Future<void> _sampleBattery() async {
    try {
      await store.record(
        _source,
        'battery_level',
        value: await _battery.batteryLevel,
        unit: '%',
      );
      await store.record(
        _source,
        'battery_state',
        value: (await _battery.batteryState).name,
      );
    } catch (_) {
      // A desktop without a battery has no values.
    }
  }

  Future<void> _sampleNetwork() async =>
      _recordNetwork(await _connectivity.checkConnectivity());

  Future<void> _recordNetwork(List<ConnectivityResult> result) => store.record(
    _source,
    'network',
    value: result.map((r) => r.name).join(','),
  );

  Future<void> _sampleIdle() async {
    final idle = await PlatformBridge.idleSeconds();
    await store.record(_source, 'idle_seconds', value: idle.round(), unit: 's');
  }

  File get _stateFile => File(p.join(appDir.path, 'collector_state.json'));

  /// Copies new Android screen events into the event store. Android keeps
  /// these events for some days, so a pull after a pause loses nothing.
  Future<void> pullScreenEvents() async {
    if (!await PlatformBridge.hasUsageAccess()) return;
    final state = await _stateFile.exists()
        ? jsonDecode(await _stateFile.readAsString()) as Map<String, dynamic>
        : <String, dynamic>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    final from =
        (state['screen_events_until'] as int?) ??
        now - const Duration(days: 7).inMilliseconds;
    for (final e in await PlatformBridge.screenEvents(from + 1, now)) {
      await store.record(
        _source,
        e['type'] as String,
        start: DateTime.fromMillisecondsSinceEpoch(e['t'] as int),
      );
    }
    state['screen_events_until'] = now;
    await _stateFile.writeAsString(jsonEncode(state));
  }
}
