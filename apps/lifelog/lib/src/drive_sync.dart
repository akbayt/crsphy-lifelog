import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// The operations that sync needs from the remote storage.
abstract class RemoteStore {
  /// Returns the ID of the child folder, and creates it when it is missing.
  Future<String> ensureFolder(String parentId, String name);
  Future<String> createFile(String parentId, String name, File file);
  Future<void> updateFile(String fileId, File file);
}

/// Uploads new and changed files under raw/ to the remote storage.
///
/// A file is uploaded when it is new, or when its size or modification time
/// changed. Only the file of the current day changes, because events are
/// appended to it.
class DriveSync {
  DriveSync({
    required this.dataRoot,
    required this.stateFile,
    required this.remote,
    required this.rootFolderId,
  });

  final Directory dataRoot;
  final File stateFile;
  final RemoteStore remote;
  final String rootFolderId;

  Future<Map<String, dynamic>> _loadState() async {
    if (!await stateFile.exists()) {
      return <String, dynamic>{
        'folders': <String, dynamic>{},
        'files': <String, dynamic>{},
      };
    }
    return jsonDecode(await stateFile.readAsString()) as Map<String, dynamic>;
  }

  Future<void> _saveState(Map<String, dynamic> state) =>
      stateFile.writeAsString(jsonEncode(state));

  /// The files that are new or changed since the last upload.
  Future<List<File>> pending() async {
    final state = await _loadState();
    final files = state['files'] as Map<String, dynamic>;
    final raw = Directory(p.join(dataRoot.path, 'raw'));
    if (!await raw.exists()) return [];
    final result = <File>[];
    await for (final entity in raw.list(recursive: true)) {
      if (entity is! File) continue;
      final rel = p.posix.joinAll(
        p.split(p.relative(entity.path, from: dataRoot.path)),
      );
      final known = files[rel] as Map<String, dynamic>?;
      final stat = await entity.stat();
      if (known == null ||
          known['size'] != stat.size ||
          known['modified'] != stat.modified.millisecondsSinceEpoch) {
        result.add(entity);
      }
    }
    result.sort((a, b) => a.path.compareTo(b.path));
    return result;
  }

  /// Uploads all pending files and returns how many were uploaded.
  Future<int> run() async {
    final state = await _loadState();
    final folders = state['folders'] as Map<String, dynamic>;
    final files = state['files'] as Map<String, dynamic>;
    var count = 0;
    for (final file in await pending()) {
      final rel = p.posix.joinAll(
        p.split(p.relative(file.path, from: dataRoot.path)),
      );
      final stat = await file.stat();
      final known = files[rel] as Map<String, dynamic>?;
      if (known != null) {
        await remote.updateFile(known['id'] as String, file);
      } else {
        final parentId = await _folderFor(p.posix.dirname(rel), folders);
        final id = await remote.createFile(
          parentId,
          p.posix.basename(rel),
          file,
        );
        files[rel] = <String, dynamic>{'id': id};
      }
      files[rel]!['size'] = stat.size;
      files[rel]!['modified'] = stat.modified.millisecondsSinceEpoch;
      await _saveState(state);
      count++;
    }
    return count;
  }

  Future<String> _folderFor(String relDir, Map<String, dynamic> folders) async {
    if (relDir == '.' || relDir.isEmpty) return rootFolderId;
    final cached = folders[relDir] as String?;
    if (cached != null) return cached;
    final parentId = await _folderFor(p.posix.dirname(relDir), folders);
    final id = await remote.ensureFolder(parentId, p.posix.basename(relDir));
    folders[relDir] = id;
    return id;
  }
}
