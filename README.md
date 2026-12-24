# bg_location_core

![Three screens of the example app: a ride, the whole trip on the map, and the settings](doc/images/demo.png)

*The example app on a simulated ride. A real line is less tidy: see [How close is the line to the road?](#how-close-is-the-line-to-the-road)*

Background location for Flutter on **Android and iOS**. It keeps recording with the screen off, stores points while offline, and lets GPS sleep when you park. The engine is written in Rust.

> **Public beta.** I am looking for testers: [how to test and report](doc/beta-testing.md).

## Install

```yaml
dependencies:
  bg_location_core: ^0.3.0-beta.2
```

| | Minimum | Then follow |
| --- | --- | --- |
| Flutter | 3.50 (Dart 3.14) | |
| iOS | 16 | [iOS setup](doc/setup-ios.md): `Info.plist` keys |
| Android | 8 (`minSdk` 26), with Google Play services | [Android setup](doc/setup-android.md): permissions and Google Play |

## Use

```dart
import 'package:bg_location_core/bg_location_core.dart';
import 'package:permission_handler/permission_handler.dart';

// Once, for example in initState.
void listen() {
  BgEngine.onLocation.listen((p) => print('${p.latitude}, ${p.longitude}'));
  BgEngine.onError.listen((e) => print('${e.component}: ${e.message}'));
}

Future<void> startTrip() async {
  // "Always" (iOS) or "all the time" (Android) keeps a trip going when the app is closed.
  if (!await Permission.locationWhenInUse.request().isGranted) return;
  await Permission.locationAlways.request();

  await BgEngine.setConfig({
    'desiredAccuracy': 'high',
    'distanceFilter': 10, // metres
    'url': 'https://example.com/locations', // leave out to keep points on the phone
  });
  await BgEngine.start();
}

Future<void> endTrip() => BgEngine.stop();
```

[Usage](doc/usage.md) has a complete app to copy, and shows how to change settings, read points and upload.

## Docs

| Page | What is in it |
| --- | --- |
| [Usage](doc/usage.md) | A complete app, changing settings, events, stored points, uploads |
| [Configuration](doc/configuration.md) | Every setting, and presets to start from |
| [iOS setup](doc/setup-ios.md) | `Info.plist`, permissions, and what iOS does not allow |
| [Android setup](doc/setup-android.md) | Foreground service, permissions, Google Play, battery optimisation |
| [The notification](doc/notification.md) | Text, icon, colour, custom layout and buttons (Android) |
| [Test the beta](doc/beta-testing.md) | Steps for a test ride, and how to report without sharing your location |
| [Example app](example/README.md) | A live map with settings |
| [Changelog](CHANGELOG.md) | What changed in each version |

## How it works

- **It sleeps when you park.** The engine switches between `MOVING` and `STATIONARY`, and wakes GPS when you leave.
- **It works offline.** Points wait in a database on the phone (by default up to 10,000 points or 7 days) and upload when the network is back.
- **It runs without Dart.** The engine starts with the app's process, so tracking resumes after a reboot or a relaunch by the system. After the user swipes the app away on an iPhone, iOS decides when that is: [iOS limits](doc/setup-ios.md#ios-limits).

## How close is the line to the road?

The engine records what the phone measures. It drops impossible jumps, but it does **not** move points onto roads, so on a real ride the line can run beside the road and cut corners.

- `'desiredAccuracy': 'high'` uses GPS and stays closest to the road. It also uses the most battery.
- `'medium'` saves battery and is less precise. The example app starts with `medium`, so expect a rougher line there; switch it to `High` in its settings to compare.
- Between tall buildings and under a roof, every setting gets worse.

If the line must lie on the road, match the points to the map on your server, for example with [Valhalla](https://github.com/valhalla/valhalla) or [OSRM](https://github.com/Project-OSRM/osrm-backend).

## License

MIT. All code here is readable source, except the engine: a prebuilt, closed-source binary in `android/repo` and `ios/bg_location_core/Frameworks`, under the same MIT license. The open-source libraries compiled into it keep their own licenses, for example [UniFFI](https://github.com/mozilla/uniffi-rs) (MPL-2.0).
