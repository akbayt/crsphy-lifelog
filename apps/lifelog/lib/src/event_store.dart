import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'config.dart';
import 'device_identity.dart';
import 'event.dart';

/// Writes events to local files. The layout is the same as in Google Drive:
/// `raw/<device ID>/<source>/<UTC date>/events.jsonl`
class EventStore {
  EventStore(this.dataRoot, this.device);

  /// The local folder that mirrors the crsphy-lifelog folder in Drive.
  final Directory dataRoot;
  final DeviceIdentity device;

  static String utcDate(DateTime t) =>
      t.toUtc().toIso8601String().substring(0, 10);

  String _dir(String source, DateTime t) =>
      p.join('raw', device.id, source, utcDate(t));

  /// Records one event and returns it.
  Future<Event> record(
    String source,
    String signal, {
    Object? value,
    String? unit,
    DateTime? start,
    DateTime? end,
    double? confidence,
    String? file,
    Map<String, Object?>? data,
  }) async {
    final event = Event(
      start: start ?? DateTime.now(),
      end: end,
      deviceId: device.id,
      deviceName: device.name,
      platform: device.platform,
      appVersion: Config.appVersion,
      source: source,
      signal: signal,
      value: value,
      unit: unit,
      confidence: confidence,
      file: file,
      data: data,
    );
    final path = File(
      p.join(dataRoot.path, _dir(source, event.start), 'events.jsonl'),
    );
    await path.parent.create(recursive: true);
    await path.writeAsString(
      '${jsonEncode(event.toJson())}\n',
      mode: FileMode.append,
      flush: true,
    );
    return event;
  }

  /// A new path for an attached file, relative to the data root.
  String attachmentPath(String source, DateTime t, String extension) {
    final stamp = t.toUtc().toIso8601String().replaceAll(':', '-');
    return p.join(_dir(source, t), '$stamp.$extension');
  }

  File resolve(String relativePath) =>
      File(p.join(dataRoot.path, relativePath));
}
