import 'package:record/record.dart';

import 'core.dart';
import 'rust/api/lifelog.dart' as rust;

/// Records a spoken report as an audio file, and an event that points to it.
class Narration {
  final _recorder = AudioRecorder();
  DateTime? _startedAt;
  String? _relative;

  bool get recording => _startedAt != null;

  Future<bool> start() async {
    if (!await _recorder.hasPermission()) return false;
    final now = DateTime.now();
    final file = await rust.attachment(
      source: 'narration',
      atMs: now.millisecondsSinceEpoch,
      fileExtension: 'm4a',
    );
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        numChannels: 1,
        bitRate: 64000,
      ),
      path: file.absolute,
    );
    _startedAt = now;
    _relative = file.relative;
    return true;
  }

  Future<void> stop() async {
    final started = _startedAt;
    final relative = _relative;
    if (started == null || relative == null) return;
    await _recorder.stop();
    _startedAt = null;
    _relative = null;
    final end = DateTime.now();
    await Core.record(
      'narration',
      'audio',
      start: started,
      end: end,
      value: end.difference(started).inMilliseconds / 1000,
      unit: 's',
      file: relative,
    );
  }
}
