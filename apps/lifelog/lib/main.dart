import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'src/collectors.dart';
import 'src/config.dart';
import 'src/core.dart';
import 'src/narration.dart';
import 'src/platform_bridge.dart';
import 'src/rust/api/lifelog.dart' as rust;
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  final appDir = await getApplicationSupportDirectory();
  final device = await rust.init(
    appDir: appDir.path,
    platform: Platform.operatingSystem,
    appVersion: Config.appVersion,
    googleClientId: Config.googleClientId,
    googleClientSecret: Config.googleClientSecret,
    driveRootFolderId: Config.driveRootFolderId,
  );
  final collectors = Collectors(appDir);
  await collectors.start();
  runApp(LifelogApp(device: device, collectors: collectors));
}

class LifelogApp extends StatelessWidget {
  const LifelogApp({super.key, required this.device, required this.collectors});

  final rust.DeviceInfo device;
  final Collectors collectors;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lifelog',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0A6B6B)),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF0A6B6B),
        brightness: Brightness.dark,
      ),
      home: HomePage(device: device, collectors: collectors),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.device, required this.collectors});

  final rust.DeviceInfo device;
  final Collectors collectors;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _narration = Narration();
  final _note = TextEditingController();
  late rust.DeviceInfo _device = widget.device;
  Timer? _syncTimer;
  bool _syncing = false;
  bool _signingIn = false;
  bool _signedIn = false;
  String _syncStatus = 'Not synced yet';
  int _pending = 0;
  bool _usageAccess = true;
  bool _launchAtLogin = false;
  int _entries = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTimer = Timer.periodic(const Duration(minutes: 10), (_) => _sync());
    _refresh().then((_) => _sync());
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
      Core.record('device', 'app_resumed');
      if (Platform.isAndroid) widget.collectors.pullScreenEvents();
      _refresh().then((_) => _sync());
    }
  }

  Future<void> _refresh() async {
    final signedIn = await rust.signedIn();
    final pending = await rust.pendingCount();
    final usage = Platform.isAndroid
        ? await PlatformBridge.hasUsageAccess()
        : true;
    final login = Platform.isMacOS
        ? await PlatformBridge.launchAtLogin()
        : false;
    if (!mounted) return;
    setState(() {
      _signedIn = signedIn;
      _pending = pending;
      _usageAccess = usage;
      _launchAtLogin = login;
    });
  }

  Future<void> _sync() async {
    if (!_signedIn || _syncing) return;
    setState(() => _syncing = true);
    try {
      final n = await rust.syncNow();
      final now = DateTime.now();
      final time =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      _syncStatus = 'Synced $time, $n files';
    } catch (e) {
      _syncStatus = 'Sync failed: $e';
    }
    if (!mounted) return;
    setState(() => _syncing = false);
    await _refresh();
  }

  Future<void> _signIn() async {
    setState(() => _signingIn = true);
    try {
      final url = await rust.signInStart();
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      await rust.signInFinish();
      await _refresh();
      await _sync();
    } catch (e) {
      _show('Sign-in failed: $e');
    }
    if (mounted) setState(() => _signingIn = false);
  }

  Future<void> _toggleNarration() async {
    if (_narration.recording) {
      await _narration.stop();
      _entries++;
      _show('Narration saved');
      _sync();
    } else if (!await _narration.start()) {
      _show('Allow the microphone to record a narration');
    }
    setState(() {});
  }

  Future<void> _saveNote() async {
    final text = _note.text.trim();
    if (text.isEmpty) return;
    await Core.record('note', 'text', value: text);
    _note.clear();
    _entries++;
    _show('Note saved');
    setState(() {});
    _sync();
  }

  Future<void> _renameDevice() async {
    final controller = TextEditingController(text: _device.name);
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
    await rust.setDeviceName(name: name);
    final device = await rust.device();
    setState(() => _device = device);
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget? _driveAction() {
    if (!Config.hasGoogleClient) return null;
    if (_signingIn) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (!_signedIn) {
      return FilledButton(onPressed: _signIn, child: const Text('Sign in'));
    }
    return IconButton(
      icon: _syncing
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync),
      onPressed: _syncing ? null : _sync,
    );
  }

  @override
  Widget build(BuildContext context) {
    final recording = _narration.recording;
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
                  onPressed: PlatformBridge.openUsageAccessSettings,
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
          if (_entries > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('$_entries entries since the app started'),
            ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Device'),
                  subtitle: Text('${_device.name}\n${_device.id}'),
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
                        : _signedIn
                        ? '$_syncStatus\n$_pending files waiting'
                        : 'Not signed in',
                  ),
                  isThreeLine: _signedIn,
                  trailing: _driveAction(),
                ),
                if (Platform.isMacOS)
                  SwitchListTile(
                    title: const Text('Start at login'),
                    value: _launchAtLogin,
                    onChanged: (v) async {
                      await PlatformBridge.setLaunchAtLogin(v);
                      await _refresh();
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
