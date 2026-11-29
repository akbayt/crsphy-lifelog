import 'dart:convert';
import 'dart:io';

import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';

/// Google sign-in with the browser and a loopback redirect. The same flow
/// works on Android and macOS. The credentials are stored in the app folder.
class DriveAuth {
  DriveAuth(this.appDir);

  final Directory appDir;
  AutoRefreshingAuthClient? _client;

  static final _clientId = ClientId(
    Config.googleClientId,
    Config.googleClientSecret,
  );
  static const _scopes = [drive.DriveApi.driveScope];

  File get _file => File(p.join(appDir.path, 'google_credentials.json'));

  bool get signedIn => _client != null;

  /// Restores a stored sign-in. Returns false when there is none.
  Future<bool> restore() async {
    if (!Config.hasGoogleClient || !await _file.exists()) return false;
    final json = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
    _use(AccessCredentials.fromJson(json));
    return true;
  }

  Future<void> signIn() async {
    final credentials = await obtainAccessCredentialsViaUserConsent(
      _clientId,
      _scopes,
      http.Client(),
      (url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
    );
    await _store(credentials);
    _use(credentials);
  }

  Future<void> signOut() async {
    _client?.close();
    _client = null;
    if (await _file.exists()) await _file.delete();
  }

  drive.DriveApi? get api => _client == null ? null : drive.DriveApi(_client!);

  void _use(AccessCredentials credentials) {
    _client?.close();
    _client = autoRefreshingClient(_clientId, credentials, http.Client());
    _client!.credentialUpdates.listen(_store);
  }

  Future<void> _store(AccessCredentials credentials) =>
      _file.writeAsString(jsonEncode(credentials.toJson()));
}
