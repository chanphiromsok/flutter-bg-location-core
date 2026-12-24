# Usage

[Back to the README](../README.md)

```dart
import 'package:bg_location_core/bg_location_core.dart';

final bg = BgLocation.instance;

await bg.configure({
  'distanceFilter': 10,
  'stationaryRadius': 30,
  'url': 'https://example.com/locations', // leave empty to record locally only
  'notificationTitle': 'Trip in progress', // Android
});

bg.onLocation.listen((r) => print('${r.latitude}, ${r.longitude}'));
bg.onStateChange.listen((s) => print('state: $s'));
bg.onLocationServicesChanged.listen((on) => print('Location switch on: $on'));

await bg.start();
// ... later
await bg.stop();
```

All settings are in [Configuration](configuration.md).

## Reading data

```dart
final fixes = await bg.getLocations(limit: 100); // newest first, so sort by timestamp to draw a trail
final stored = await bg.getCount();
final metres = await bg.getOdometer();
await bg.sync();                // upload now
await bg.destroyLocations();    // delete everything stored
```

## Events

`bg.events` is every event in order, and typed streams pick one kind: `onLocation`, `onStillFix`, `onStateChange`, `onActivityChange`, `onSync`, `onAuthorizationFailed`, `onLocationServicesChanged`, `onNotificationAction`, `onError`.

Events reach Dart **only while a Flutter engine is attached**. When the app is closed, tracking carries on natively and the fixes are stored, so read them back with `getLocations` when the app opens.

## Good to know

- Dart code does not run in the background. Do background work natively, or read the stored fixes when the app opens.
- An emulator or simulator needs a mock route.
