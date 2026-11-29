import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// The identity of this installation. The ID is created at the first start
/// and never changes, so the data of each device stays separate.
class DeviceIdentity {
  DeviceIdentity({
    required this.id,
    required this.name,
    required this.platform,
  });

  final String id;
  String name;
  final String platform;

  static Future<DeviceIdentity> load(Directory appDir) async {
    final file = File(p.join(appDir.path, 'device.json'));
    final platform = Platform.operatingSystem;
    if (await file.exists()) {
      final json =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return DeviceIdentity(
        id: json['id'] as String,
        name: json['name'] as String,
        platform: platform,
      );
    }
    final identity = DeviceIdentity(
      id: const Uuid().v4(),
      name: '$platform ${Platform.localHostname}',
      platform: platform,
    );
    await identity.save(appDir);
    return identity;
  }

  Future<void> save(Directory appDir) async {
    final file = File(p.join(appDir.path, 'device.json'));
    await file.writeAsString(jsonEncode({'id': id, 'name': name}));
  }
}
