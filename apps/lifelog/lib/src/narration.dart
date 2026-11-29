import 'package:record/record.dart';

import 'event_store.dart';

/// Records a spoken report as an audio file, and an event that points to it.
class Narration {
  Narration(this.store);

  final EventStore store;
  final _recorder = AudioRecorder();
  DateTime? _startedAt;
  String? _path;

  bool get recording => _startedAt != null;

  Future<bool> start() async {
    if (!await _recorder.hasPermission()) return false;
    final now = DateTime.now();
    final rel = store.attachmentPath('narration', now, 'm4a');
    final file = store.resolve(rel);
    await file.parent.create(recursive: true);
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        numChannels: 1,
        bitRate: 64000,
      ),
      path: file.path,
    );
    _startedAt = now;
    _path = rel;
    return true;
  }

  Future<void> stop() async {
    final started = _startedAt;
    final rel = _path;
    if (started == null || rel == null) return;
    await _recorder.stop();
    _startedAt = null;
    _path = null;
    final end = DateTime.now();
    await store.record(
      'narration',
      'audio',
      start: started,
      end: end,
      value: end.difference(started).inMilliseconds / 1000,
      unit: 's',
      file: rel,
    );
  }
}
