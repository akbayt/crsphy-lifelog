import 'package:uuid/uuid.dart';

/// One recorded observation. The format is defined in
/// contracts/event.schema.json at the repository root.
class Event {
  Event({
    String? id,
    required this.start,
    this.end,
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.appVersion,
    required this.source,
    required this.signal,
    this.value,
    this.unit,
    this.confidence,
    this.file,
    this.data,
  }) : id = id ?? const Uuid().v4();

  final String id;
  final DateTime start;
  final DateTime? end;
  final String deviceId;
  final String deviceName;
  final String platform;
  final String appVersion;
  final String source;
  final String signal;
  final Object? value;
  final String? unit;
  final double? confidence;

  /// Path of an attached file, relative to the data root, for example audio.
  final String? file;
  final Map<String, Object?>? data;

  Map<String, Object?> toJson() {
    final local = start.toLocal();
    return {
      'id': id,
      'start': start.toUtc().toIso8601String(),
      if (end != null) 'end': end!.toUtc().toIso8601String(),
      'tz': local.timeZoneName,
      'utc_offset_min': local.timeZoneOffset.inMinutes,
      'device_id': deviceId,
      'device_name': deviceName,
      'platform': platform,
      'app_version': appVersion,
      'source': source,
      'signal': signal,
      'value': value,
      if (unit != null) 'unit': unit,
      if (confidence != null) 'confidence': confidence,
      if (file != null) 'file': file,
      if (data != null) 'data': data,
    };
  }
}
