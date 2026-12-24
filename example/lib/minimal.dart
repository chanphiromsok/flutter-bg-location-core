// The smallest useful app: ask, set up, start, show the last point.
//   flutter run -t lib/minimal.dart
import 'dart:async';

import 'package:bg_location_core/bg_location_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const MaterialApp(home: TripPage()));

class TripPage extends StatefulWidget {
  const TripPage({super.key});

  @override
  State<TripPage> createState() => _TripPageState();
}

class _TripPageState extends State<TripPage> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  EngineState _state = EngineState.disabled;
  String _message = 'No point yet';

  @override
  void initState() {
    super.initState();
    _subscriptions.addAll([
      BgEngine.onLocation.listen(
        (point) =>
            setState(() => _message = '${point.latitude}, ${point.longitude}'),
      ),
      BgEngine.onStateChange.listen((state) => setState(() => _state = state)),
      // Permission withdrawn, upload failed and so on: always show or log these.
      BgEngine.onError.listen(
        (error) => setState(() => _message = error.message),
      ),
    ]);
    _showState();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  /// The engine may have been recording while the app was closed.
  Future<void> _showState() async {
    final state = await BgEngine.state();
    if (mounted) setState(() => _state = state);
  }

  Future<void> _start() async {
    // 1. Ask. "Always" can only be asked after "while using".
    if (!await Permission.locationWhenInUse.request().isGranted) return;
    await Permission.locationAlways.request();

    // 2. Set up. The engine saves this, so later you only send what changes.
    await BgEngine.setConfig({
      'desiredAccuracy': 'high',
      'distanceFilter': 10, // metres
      'stopTimeoutMs': 180000, // a trip ends after 3 minutes in one place
      'url': '', // your server; empty keeps the points on the phone
    });

    // 3. Go. It keeps recording with the screen off.
    await BgEngine.start();
  }

  @override
  Widget build(BuildContext context) {
    final tracking = _state != EngineState.disabled;
    return Scaffold(
      appBar: AppBar(title: Text(_state.name)),
      body: Center(child: Text(_message)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: tracking ? BgEngine.stop : _start,
        label: Text(tracking ? 'Stop' : 'Start'),
      ),
    );
  }
}
