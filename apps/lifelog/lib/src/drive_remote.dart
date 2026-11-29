import 'dart:io';

import 'package:googleapis/drive/v3.dart' as drive;

import 'drive_sync.dart';

const _folderType = 'application/vnd.google-apps.folder';

/// Google Drive implementation of [RemoteStore].
class DriveRemote implements RemoteStore {
  DriveRemote(this.api);

  final drive.DriveApi api;

  @override
  Future<String> ensureFolder(String parentId, String name) async {
    final found = await api.files.list(
      q:
          "'$parentId' in parents and name = '$name' "
          "and mimeType = '$_folderType' and trashed = false",
      $fields: 'files(id)',
      spaces: 'drive',
    );
    final existing = found.files;
    if (existing != null && existing.isNotEmpty) return existing.first.id!;
    final created = await api.files.create(
      drive.File()
        ..name = name
        ..mimeType = _folderType
        ..parents = [parentId],
      $fields: 'id',
    );
    return created.id!;
  }

  @override
  Future<String> createFile(String parentId, String name, File file) async {
    final created = await api.files.create(
      drive.File()
        ..name = name
        ..parents = [parentId],
      uploadMedia: drive.Media(file.openRead(), await file.length()),
      $fields: 'id',
    );
    return created.id!;
  }

  @override
  Future<void> updateFile(String fileId, File file) async {
    await api.files.update(
      drive.File(),
      fileId,
      uploadMedia: drive.Media(file.openRead(), await file.length()),
    );
  }
}
