import 'dart:async';

import 'package:bg_location_core/bg_location_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'trail_map.dart';

void main() => runApp(const ExampleApp());

/// Safe defaults for a demo. `url` is applied separately from the text field: with no upload URL the engine only
/// records locally, so nothing is sent (and nothing piles up as failed uploads) until you enter one.
const _demoConfig = <String, Object?>{
  'desiredAccuracy': 'high',
  'backgroundDesiredAccuracy': 'high',
  'locationUpdateIntervalMs': 5000,
  'distanceFilter': 10.0,
  'maxAccuracy': 50.0,
  'stationaryRadius': 30.0,
  'stopTimeoutMs': 180000,
  'notificationChannelId': 'bg_location_example',
  'notificationTitle': 'bg_location_core is recording',
  'notificationText': 'Saving your trail with low battery use',
};

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'bg_location_core',
    theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _bg = BgLocation.instance;
  final _url = TextEditingController();
  final _log = <String>[];
  StreamSubscription<BgEvent>? _sub;

  int _tab = 0;
  bool _mapVisited = false; // build the map the first time its tab is opened
  EngineState _state = EngineState.disabled;
  bool _enabled = false;
  int _count = 0;
  double _odometer = 0;
  LocationRecord? _last;
  String? _error;
  Map<Permission, PermissionStatus> _permissions = {};

  static final _wanted = <Permission, String>{
    Permission.locationWhenInUse: 'Location',
    Permission.locationAlways: 'Location, all the time',
    Permission.activityRecognition: 'Physical activity',
    Permission.notification: 'Notifications',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = _bg.events.listen(_onEvent, onError: (Object e) => _setError('$e'));
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _url.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Coming back from Settings may have changed permissions. (The engine tracks foreground natively.)
    if (s == AppLifecycleState.resumed) _refresh();
  }

  void _setError(String? message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _refresh() async {
    try {
      await _bg.configure();
      final state = await _bg.state();
      final enabled = await _bg.isEnabled();
      final count = await _bg.getCount();
      final odometer = await _bg.getOdometer();
      final permissions = {for (final p in _wanted.keys) p: await p.status};
      if (!mounted) return;
      setState(() {
        _state = state;
        _enabled = enabled;
        _count = count;
        _odometer = odometer;
        _permissions = permissions;
        _error = null;
      });
    } catch (e) {
      _setError('$e');
    }
  }

  void _onEvent(BgEvent e) {
    final line = switch (e) {
      LocationEvent(:final record) => 'location ${_fmt(record)}',
      StillFixEvent(:final record) => 'still fix (not stored) ${_fmt(record)}',
      StateChangeEvent(:final state) => 'state -> $state',
      ActivityChangeEvent(:final activity) => 'activity -> $activity',
      SyncEvent(:final status, :final count) => 'sync $status ($count rows)',
      AuthorizationFailedEvent(:final status) => 'auth failed $status',
      LocationServicesEvent(:final enabled) =>
        'location services ${enabled ? 'on' : 'OFF'}',
      NotificationActionEvent(:final action) => 'notification button $action',
      ErrorEvent(:final component, :final message) =>
        'error [$component] $message',
    };
    if (!mounted) return;
    setState(() {
      _log.insert(0, '${TimeOfDay.now().format(context)}  $line');
      if (_log.length > 200) _log.removeLast();
      if (e is LocationEvent) _last = e.record;
      if (e is StillFixEvent) _last = e.record;
    });
    _refresh();
  }

  String _fmt(LocationRecord r) =>
      '${r.latitude.toStringAsFixed(5)}, ${r.longitude.toStringAsFixed(5)} ±${r.accuracy.round()} m';

  /// Android asks for foreground location first; "all the time" is a separate step the system sends to Settings.
  Future<void> _requestPermissions() async {
    await Permission.notification.request();
    await Permission.activityRecognition.request();
    final foreground = await Permission.locationWhenInUse.request();
    if (foreground.isGranted) await Permission.locationAlways.request();
    await _refresh();
  }

  Future<void> _start() async {
    try {
      if (!await Permission.locationWhenInUse.isGranted) {
        await _requestPermissions();
        if (!await Permission.locationWhenInUse.isGranted) {
          return _setError('Location permission is needed to track.');
        }
      }
      await _bg.configure({..._demoConfig, 'url': _url.text.trim()});
      await _bg.start();
      await _refresh();
    } catch (e) {
      _setError('$e');
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _refresh();
    } catch (e) {
      _setError('$e');
    }
  }

  bool _granted(Permission p) => _permissions[p]?.isGranted ?? false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tracking = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _enabled ? _state.name.toUpperCase() : 'OFF',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  'Stored fixes: $_count    Distance: ${(_odometer / 1000).toStringAsFixed(2)} km',
                ),
                Text(_last == null ? 'No fix yet' : 'Last: ${_fmt(_last!)}'),
              ],
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_error!, style: TextStyle(color: scheme.error)),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: _enabled ? null : _start,
              child: const Text('Start'),
            ),
            OutlinedButton(
              onPressed: _enabled ? () => _run(_bg.stop) : null,
              child: const Text('Stop'),
            ),
            OutlinedButton(
              onPressed: () => _run(_bg.sync),
              child: const Text('Sync now'),
            ),
            OutlinedButton(
              onPressed: () => _run(_bg.destroyLocations),
              child: const Text('Clear stored'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Permissions', style: Theme.of(context).textTheme.titleMedium),
        for (final entry in _wanted.entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _granted(entry.key)
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              color: _granted(entry.key) ? Colors.green : scheme.outline,
            ),
            title: Text(entry.value),
            subtitle: Text(_permissions[entry.key]?.name ?? '...'),
          ),
        Row(
          children: [
            FilledButton.tonal(
              onPressed: _requestPermissions,
              child: const Text('Request permissions'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: openAppSettings,
              child: const Text('Open settings'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _url,
          decoration: const InputDecoration(
            labelText: 'Upload URL (optional)',
            helperText: 'Empty = record locally only. Applied on Start.',
            border: OutlineInputBorder(),
          ),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 16),
        Text('Events', style: Theme.of(context).textTheme.titleMedium),
        const Divider(),
        if (_log.isEmpty)
          const Text('Nothing yet. Start tracking and move around.'),
        for (final line in _log)
          Text(
            line,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('bg_location_core')),
      body: IndexedStack(
        index: _tab,
        children: [
          tracking,
          if (_mapVisited) TrailMap(bg: _bg) else const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          if (i == 1) _mapVisited = true;
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.my_location),
            label: 'Tracking',
          ),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Map'),
        ],
      ),
    );
  }
}
