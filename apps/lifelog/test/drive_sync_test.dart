import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifelog/src/drive_sync.dart';
import 'package:path/path.dart' as p;

class FakeRemote implements RemoteStore {
  final folders = <String, String>{};
  final created = <String, String>{};
  final updated = <String>[];
  var _next = 0;

  @override
  Future<String> ensureFolder(String parentId, String name) async =>
      folders.putIfAbsent('$parentId/$name', () => 'folder${_next++}');

  @override
  Future<String> createFile(String parentId, String name, File file) async {
    final id = 'file${_next++}';
    created['$parentId/$name'] = id;
    return id;
  }

  @override
  Future<void> updateFile(String fileId, File file) async =>
      updated.add(fileId);
}

void main() {
  late Directory root;
  late FakeRemote remote;
  late DriveSync sync;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('lifelog');
    remote = FakeRemote();
    sync = DriveSync(
      dataRoot: Directory(p.join(root.path, 'data')),
      stateFile: File(p.join(root.path, 'sync_state.json')),
      remote: remote,
      rootFolderId: 'root',
    );
  });

  tearDown(() => root.delete(recursive: true));

  Future<File> write(String rel, String content) async {
    final f = File(p.join(root.path, 'data', rel));
    await f.parent.create(recursive: true);
    await f.writeAsString(content);
    return f;
  }

  test('creates the folder chain and uploads new files one time', () async {
    await write('raw/d1/device/2026-11-29/events.jsonl', 'a\n');
    await write('raw/d1/note/2026-11-29/events.jsonl', 'b\n');

    expect(await sync.run(), 2);
    expect(remote.created, hasLength(2));
    expect(remote.folders.keys, contains('root/raw'));
    expect(await sync.run(), 0);
  });

  test('uploads a changed file again as an update', () async {
    final f = await write('raw/d1/device/2026-11-29/events.jsonl', 'a\n');
    await sync.run();
    await f.writeAsString('b\n', mode: FileMode.append);

    expect(await sync.pending(), hasLength(1));
    expect(await sync.run(), 1);
    expect(remote.updated, hasLength(1));
    expect(remote.created, hasLength(1));
  });
}
