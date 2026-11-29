import 'package:flutter/services.dart';

/// Calls into the native code of each platform.
class PlatformBridge {
  static const _methods = MethodChannel('lifelog/platform');
  static const _events = EventChannel('lifelog/platform_events');

  // Android

  static Future<bool> hasUsageAccess() async =>
      await _methods.invokeMethod<bool>('hasUsageAccess') ?? false;

  static Future<void> openUsageAccessSettings() =>
      _methods.invokeMethod('openUsageAccessSettings');

  /// Screen and lock events from Android usage statistics, as
  /// {t: epoch milliseconds, type: name}.
  static Future<List<Map<String, Object?>>> screenEvents(
    int fromMs,
    int toMs,
  ) async {
    final list =
        await _methods.invokeListMethod<Map>('screenEvents', {
          'from': fromMs,
          'to': toMs,
        }) ??
        [];
    return [for (final e in list) e.cast<String, Object?>()];
  }

  // macOS

  /// Seconds since the last keyboard or mouse input.
  static Future<double> idleSeconds() async =>
      await _methods.invokeMethod<double>('idleSeconds') ?? 0;

  static Future<bool> launchAtLogin() async =>
      await _methods.invokeMethod<bool>('launchAtLogin') ?? false;

  static Future<void> setLaunchAtLogin(bool enabled) =>
      _methods.invokeMethod('setLaunchAtLogin', enabled);

  /// Sleep, wake, screen and lock events, as {t: epoch milliseconds, type: name}.
  static Stream<Map<String, Object?>> systemEvents() => _events
      .receiveBroadcastStream()
      .map((e) => (e as Map).cast<String, Object?>());
}
