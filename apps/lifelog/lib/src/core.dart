import 'dart:convert';

import 'rust/api/lifelog.dart' as rust;

/// The Dart side of lifelog-core. It adds the local time zone, which Dart
/// knows reliably on every platform, and encodes values as JSON.
class Core {
  static Future<void> record(
    String source,
    String signal, {
    Object? value,
    String? unit,
    DateTime? start,
    DateTime? end,
    String? file,
  }) {
    final local = (start ?? DateTime.now()).toLocal();
    return rust.record(
      source: source,
      signal: signal,
      valueJson: value == null ? null : jsonEncode(value),
      unit: unit,
      startMs: start?.millisecondsSinceEpoch,
      endMs: end?.millisecondsSinceEpoch,
      file: file,
      tz: local.timeZoneName,
      utcOffsetMin: local.timeZoneOffset.inMinutes,
    );
  }
}
