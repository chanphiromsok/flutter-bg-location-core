# bg_location_core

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

Ask for location permission first ("Always" on iOS, "all the time" on Android). Then:

```dart
import 'package:bg_location_core/bg_location_core.dart';

final bg = BgLocation.instance;

await bg.configure({
  'distanceFilter': 10,
  'url': 'https://example.com/locations', // leave empty to record on the phone only
});
bg.onLocation.listen((r) => print('${r.latitude}, ${r.longitude}'));

await bg.start();
// ... later
await bg.stop();
```

## Docs

| Page | What is in it |
| --- | --- |
| [Usage](doc/usage.md) | Start and stop, events, reading stored points |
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

## License

MIT. All code here is readable source, except the engine: a prebuilt, closed-source binary in `android/repo` and `ios/bg_location_core/Frameworks`, under the same MIT license. The open-source libraries compiled into it keep their own licenses, for example [UniFFI](https://github.com/mozilla/uniffi-rs) (MPL-2.0).
