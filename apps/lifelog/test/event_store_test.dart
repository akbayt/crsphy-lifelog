import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifelog/src/device_identity.dart';
import 'package:lifelog/src/event_store.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late EventStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('lifelog');
    store = EventStore(
      root,
      DeviceIdentity(id: 'device-1', name: 'test', platform: 'macos'),
    );
  });

  tearDown(() => root.delete(recursive: true));

  test('appends events to the daily file of their source', () async {
    final t = DateTime.utc(2026, 11, 29, 23, 30);
    await store.record(
      'device',
      'battery_level',
      value: 80,
      unit: '%',
      start: t,
    );
    await store.record('device', 'network', value: 'wifi', start: t);

    final file = File(
      p.join(
        root.path,
        'raw',
        'device-1',
        'device',
        '2026-11-29',
        'events.jsonl',
      ),
    );
    final lines = await file.readAsLines();
    expect(lines, hasLength(2));
    final first = jsonDecode(lines.first) as Map<String, dynamic>;
    expect(first['signal'], 'battery_level');
    expect(first['value'], 80);
    expect(first['start'], '2026-11-29T23:30:00.000Z');
    expect(first['device_id'], 'device-1');
  });

  test(
    'an event has only the fields of the contract, and all required ones',
    () async {
      await store.record('note', 'text', value: 'drank water');
      final schema = jsonDecode(
        await File('../../contracts/event.schema.json').readAsString(),
      ) as Map<String, dynamic>;
      final dir = Directory(p.join(root.path, 'raw', 'device-1', 'note'));
      final file =
          (await dir.list(recursive: true).firstWhere((e) => e is File))
              as File;
      final event =
          jsonDecode((await file.readAsLines()).single) as Map<String, dynamic>;
      final required = (schema['required'] as List).cast<String>();
      final allowed = (schema['properties'] as Map).keys.toSet();
      expect(event.keys.toSet().containsAll(required), isTrue);
      expect(allowed.containsAll(event.keys), isTrue);
    },
  );

  test('attachment paths sit next to the events of their day', () {
    final rel = store.attachmentPath(
      'narration',
      DateTime.utc(2026, 11, 29, 8, 5, 3),
      'm4a',
    );
    expect(
      rel,
      p.join(
        'raw',
        'device-1',
        'narration',
        '2026-11-29',
        '2026-11-29T08-05-03.000Z.m4a',
      ),
    );
  });
}
