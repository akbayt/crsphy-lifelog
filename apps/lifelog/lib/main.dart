import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'src/collectors.dart';
import 'src/config.dart';
import 'src/device_identity.dart';
import 'src/drive_auth.dart';
import 'src/drive_remote.dart';
import 'src/drive_sync.dart';
import 'src/event_store.dart';
import 'src/narration.dart';
import 'src/platform_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appDir = await getApplicationSupportDirectory();
  final dataRoot = Directory(p.join(appDir.path, 'data'));
  await dataRoot.create(recursive: true);
  final device = await DeviceIdentity.load(appDir);
  final store = EventStore(dataRoot, device);
  final auth = DriveAuth(appDir);
  await auth.restore();
  final collectors = Collectors(store, appDir);
  await collectors.start();
  runApp(
    LifelogApp(
      services: Services(appDir, dataRoot, device, store, auth, collectors),
    ),
  );
}

class Services {
  Services(
    this.appDir,
    this.dataRoot,
    this.device,
    this.store,
    this.auth,
    this.collectors,
  ) : narration = Narration(store);

  final Directory appDir;
  final Directory dataRoot;
  final DeviceIdentity device;
  final EventStore store;
  final DriveAuth auth;
  final Collectors collectors;
  final Narration narration;

  DriveSync? sync() {
    final api = auth.api;
    if (api == null) return null;
    return DriveSync(
      dataRoot: dataRoot,
      stateFile: File(p.join(appDir.path, 'sync_state.json')),
      remote: DriveRemote(api),
      rootFolderId: Config.driveRootFolderId,
    );
  }
}

class LifelogApp extends StatelessWidget {
  const LifelogApp({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lifelog',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0A6B6B)),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF0A6B6B),
        brightness: Brightness.dark,
      ),
      home: HomePage(services: services),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.services});

  final Services services;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  Services get s => widget.services;
  final _note = TextEditingController();
  Timer? _syncTimer;
  bool _syncing = false;
  String _syncStatus = 'Not synced yet';
  int _pending = 0;
  bool _usageAccess = true;
  bool _launchAtLogin = false;
  int _entriesToday = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _syncTimer = Timer.periodic(const Duration(minutes: 10), (_) => _sync());
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    _note.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      s.store.record('device', 'app_resumed');
      if (Platform.isAndroid) s.collectors.pullScreenEvents();
      _refresh();
      _sync();
    }
  }

  Future<void> _refresh() async {
    final pending = await s.sync()?.pending() ?? [];
    final usage = Platform.isAndroid
        ? await PlatformBridge.hasUsageAccess()
        : true;
    final login = Platform.isMacOS
        ? await PlatformBridge.launchAtLogin()
        : false;
    if (!mounted) return;
    setState(() {
      _pending = pending.length;
      _usageAccess = usage;
      _launchAtLogin = login;
    });
  }

  Future<void> _sync() async {
    final sync = s.sync();
    if (sync == null || _syncing) return;
    setState(() => _syncing = true);
    try {
      final n = await sync.run();
      final now = DateTime.now();
      final time =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      _syncStatus = 'Synced $time, $n files';
    } catch (e) {
      _syncStatus = 'Sync failed: $e';
    }
    if (!mounted) return;
    setState(() => _syncing = false);
    _refresh();
  }

  Future<void> _signIn() async {
    try {
      await s.auth.signIn();
      await _sync();
    } catch (e) {
      _show('Sign-in failed: $e');
    }
    setState(() {});
  }

  Future<void> _toggleNarration() async {
    if (s.narration.recording) {
      await s.narration.stop();
      _entriesToday++;
      _show('Narration saved');
      _sync();
    } else if (!await s.narration.start()) {
      _show('Allow the microphone to record a narration');
    }
    setState(() {});
  }

  Future<void> _saveNote() async {
    final text = _note.text.trim();
    if (text.isEmpty) return;
    await s.store.record('note', 'text', value: text);
    _note.clear();
    _entriesToday++;
    _show('Note saved');
    setState(() {});
    _sync();
  }

  Future<void> _renameDevice() async {
    final controller = TextEditingController(text: s.device.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Device name'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    s.device.name = name;
    await s.device.save(s.appDir);
    setState(() {});
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final recording = s.narration.recording;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Lifelog')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!_usageAccess)
            Card(
              child: ListTile(
                title: const Text('Allow usage access'),
                subtitle: const Text(
                  'Needed to record the active time of the phone.',
                ),
                trailing: FilledButton(
                  onPressed: () async {
                    await PlatformBridge.openUsageAccessSettings();
                  },
                  child: const Text('Open settings'),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Center(
            child: Column(
              children: [
                SizedBox(
                  width: 140,
                  height: 140,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      backgroundColor: recording
                          ? scheme.error
                          : scheme.primary,
                    ),
                    onPressed: _toggleNarration,
                    child: Icon(recording ? Icons.stop : Icons.mic, size: 56),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  recording
                      ? 'Recording. Tap to stop.'
                      : 'Tap and say what you did.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Or type what you did',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: const Icon(Icons.send),
                onPressed: _saveNote,
              ),
            ),
            onSubmitted: (_) => _saveNote(),
          ),
          if (_entriesToday > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('$_entriesToday entries since the app started'),
            ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Device'),
                  subtitle: Text('${s.device.name}\n${s.device.id}'),
                  isThreeLine: true,
                  trailing: IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: _renameDevice,
                  ),
                ),
                ListTile(
                  title: const Text('Google Drive'),
                  subtitle: Text(
                    !Config.hasGoogleClient
                        ? 'No Google client in this build'
                        : s.auth.signedIn
                        ? '$_syncStatus\n$_pending files waiting'
                        : 'Not signed in',
                  ),
                  isThreeLine: s.auth.signedIn,
                  trailing: !Config.hasGoogleClient
                      ? null
                      : s.auth.signedIn
                      ? IconButton(
                          icon: _syncing
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.sync),
                          onPressed: _syncing ? null : _sync,
                        )
                      : FilledButton(
                          onPressed: _signIn,
                          child: const Text('Sign in'),
                        ),
                ),
                if (Platform.isMacOS)
                  SwitchListTile(
                    title: const Text('Start at login'),
                    value: _launchAtLogin,
                    onChanged: (v) async {
                      await PlatformBridge.setLaunchAtLogin(v);
                      _refresh();
                    },
                  ),
                ListTile(
                  title: const Text('Version'),
                  subtitle: Text(Config.appVersion),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
