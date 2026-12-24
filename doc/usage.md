# Usage

[Back to the README](../README.md)

`BgEngine` is the whole API. There is one engine per app and it starts with the app, so there is nothing to create first: change settings with `BgEngine.setConfig`, then call `BgEngine.start`.

- [A complete app](#a-complete-app)
- [Change settings](#change-settings)
- [Listen to events](#listen-to-events)
- [Read stored points](#read-stored-points)
- [Upload to your server](#upload-to-your-server)
- [Good to know](#good-to-know)

## A complete app

This is [`example/lib/minimal.dart`](../example/lib/minimal.dart). It needs [`permission_handler`](https://pub.dev/packages/permission_handler) and [`material_ui`](https://pub.dev/packages/material_ui), and the [iOS](setup-ios.md) or [Android](setup-android.md) setup.

```dart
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
```

## Change settings

Send only what changes, at any time, also during a trip. The engine saves it and uses it at once.

```dart
// Save battery from now on.
await BgEngine.setConfig({
  'desiredAccuracy': 'medium',
  'locationUpdateIntervalMs': 10000,
});

// Back to the default of one setting.
await BgEngine.setConfig({'desiredAccuracy': null});

// What is in effect right now, defaults included.
final config = await BgEngine.getConfig();
```

An unknown key or a wrong type throws a `PlatformException` that names the problem, and changes nothing. All settings are in [Configuration](configuration.md).

## Listen to events

```dart
BgEngine.onLocation.listen((point) => print('${point.latitude}, ${point.longitude}'));
BgEngine.onStateChange.listen((state) => print(state)); // disabled, stationary or moving
BgEngine.onError.listen((error) => print('${error.component}: ${error.message}'));
```

| Stream | When |
| --- | --- |
| `onLocation` | A point was recorded |
| `onStillFix` | A point while parked; it is not stored |
| `onStateChange` | A trip started or ended, or tracking was switched |
| `onActivityChange` | `ON_FOOT`, `IN_VEHICLE` and so on |
| `onSync` | An upload finished |
| `onAuthorizationFailed` | Your server refused the login token |
| `onError` | Something needs attention, such as a missing permission |
| `onLocationServicesChanged` | The phone's Location switch changed (Android) |
| `onNotificationAction` | A button in the notification was pressed (Android) |
| `events` | All of them, in order |

Events reach Dart **only while a Flutter engine is attached**. When the app is closed, tracking carries on natively and the points are stored: read them when the app opens.

## Read stored points

```dart
final points = await BgEngine.getLocations(limit: 100); // newest first
final trail = points.reversed.toList(); // oldest first, to draw a line
final stored = await BgEngine.getCount();
final metres = await BgEngine.getOdometer();

await BgEngine.resetOdometer(); // start a new trip at 0
await BgEngine.destroyLocations(); // delete every stored point
```

## Upload to your server

```dart
await BgEngine.setConfig({
  'url': 'https://api.example.com/locations',
  'batchSync': true, // many points in one request
});
await BgEngine.setAuthTokens(accessToken: accessToken, refreshToken: refreshToken);

BgEngine.onSync.listen((sync) => print('${sync.count} points, HTTP ${sync.status}'));
await BgEngine.sync(); // now, instead of waiting for the next point
```

The engine uploads by itself and tries again after a failure; until then the points wait on the phone. A batch that your server refuses again and again is set aside, so that newer points are not held up.

## Good to know

- Dart code does not run in the background. Do background work natively, or read the stored points when the app opens.
- An emulator or simulator needs a mock route.
- In a unit test, `BgEngine.mock` replaces the native side with fakes.
