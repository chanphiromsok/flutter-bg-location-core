# bg_location_core

Headless background location tracking for Flutter on **Android and iOS**, powered by a shared Rust core.

- **Battery-aware.** A state machine (`DISABLED`, `STATIONARY`, `MOVING`) sleeps GPS while the phone is parked and wakes it on movement.
- **Offline-first.** Fixes go into a local SQLite outbox and upload in batches with retry; a batch that keeps failing is quarantined so newer data is not blocked.
- **Survives the app.** The native engine starts with the process, so tracking resumes after a reboot or a system relaunch, with no Dart code running. (iOS decides when to relaunch a closed app: see [iOS limits](#ios-limits).)
- **Thin bridge.** There is no tracking logic in Dart. The engine decides everything, and this package forwards commands and events.

> **What is open and what is not.** Everything in this repository is readable source, except the engine: a prebuilt, closed-source binary in `android/repo` and `ios/bg_location_core/Frameworks`. The package, the binary included, is under the MIT license. The open-source libraries compiled into the binary keep their own licenses, for example [UniFFI](https://github.com/mozilla/uniffi-rs) (MPL-2.0).

## Beta: testers wanted

Phone makers limit background apps in different ways, so what this beta needs most is real trips on many different phones. iOS support is new, so iPhone trips are just as welcome.

1. Run the example app from this repository, or add the plugin to a test app.
   ```sh
   git clone https://github.com/chanphiromsok/flutter-bglc.git
   cd flutter-bglc/example
   flutter run --release
   ```
   On an iPhone, first open `ios/Runner.xcworkspace` in Xcode and choose your own team under Signing.
2. Tap **LET'S ROLL** and allow location "all the time" ("Always" on iOS).
3. Turn the screen off and take a trip of 15 minutes or more. Then stay in one place for 10 minutes.
4. Open the app and look at the line on the map. Look for missing parts, wrong jumps, a late start, or a trip that never ends.
5. [Send a beta report](https://github.com/chanphiromsok/flutter-bglc/issues/new?template=beta-report.yml). "It worked" is useful too. If something went wrong, attach the file from **Settings > Share report** in the app: it is the engine's log without any location, address or token.

**Your location is private. Reports here are public.** Do not post screenshots of the app, because the map shows where you were, and never attach the raw files: `audit.log` holds every position, and `outbox.db` holds positions and login tokens.

The example app sends your points nowhere unless you enter an upload address in its settings. The map downloads tiles for the area you look at from openfreemap.org, and a font for Khmer names from cdn.jsdelivr.net.

Not yet tested on a real phone: this plugin on any iPhone (only the simulator; the engine itself runs on iPhones), Android 8, `directGps` over long trips, and this version's change to the Android stop timer with the screen off. That last one decides when a trip ends, so step 3 matters most.

## Install

```yaml
dependencies:
  bg_location_core: ^0.3.0-beta.2
```

You need **Flutter 3.50 / Dart 3.14** or newer. The package bundles the prebuilt engine, so you add no other dependency.

- **Android:** `minSdk` **26** (Android 8) or higher. The plugin's manifest already declares the permissions, the tracking service and the receivers.
- **iOS:** a minimum of **iOS 16**, and the `Info.plist` keys below.

## iOS setup

1. Open `ios/Runner.xcworkspace` in Xcode and set **Minimum Deployments** to 16.0. With CocoaPods, also set `platform :ios, '16.0'` in `ios/Podfile`.
2. Add these keys to `ios/Runner/Info.plist`, with your own texts:

```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>Shows where you are while the app is open.</string>
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>Keeps recording your trip while the app is in the background or closed.</string>
<key>NSMotionUsageDescription</key>
<string>Tells walking from driving, to notice when a trip starts and stops.</string>
<key>UIBackgroundModes</key>
<array>
  <string>location</string>
  <string>fetch</string>
</array>
<key>BGTaskSchedulerPermittedIdentifiers</key>
<array>
  <string>com.core.bglocation.watchdog</string>
</array>
```

3. Ask for location while in use, then for "Always", before `start()`, for example with `permission_handler` (with CocoaPods it also needs its `PERMISSION_LOCATION` macro; see its README).

No `AppDelegate` code is needed. The engine starts with the app, also when iOS relaunches it in the background without a window, where Flutter plugins may never be loaded.

### iOS limits

- **A closed app comes back late.** After the user swipes the app away, iOS relaunches it only when it notices a larger move, usually after some hundred metres and sometimes much later. The part in between is missing: the first point after it has `"gap":"estimated"`. No app can avoid this.
- **"Always" and Background App Refresh matter.** With "While Using" only, tracking does not come back after the app is closed. The engine reports both through `onError`.
- **No interval setting in iOS.** `locationUpdateIntervalMs` works by dropping points that arrive too soon.
- **Nothing to show or press.** iOS shows its own location indicator, so the notification settings, `onNotificationAction`, `onLocationServicesChanged` and the battery-optimisation helpers are for Android only. `setForeground` does nothing: the engine follows the app by itself.

## Android: foreground service, permissions and Google Play

While it is actively tracking, the engine runs an Android **foreground service of type `location`** and shows a persistent notification. This is what keeps the process alive. Know what that means for your app:

- **Permissions declared by the package:** `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `RECEIVE_BOOT_COMPLETED`, `INTERNET`, `POST_NOTIFICATIONS`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`.
- **Not declared, on purpose:** `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, `SCHEDULE_EXACT_ALARM` (both restricted by Google Play) and `ACTIVITY_RECOGNITION`. Add `ACTIVITY_RECOGNITION` yourself only if you set `enableActivityRecognition`.
- **Your app asks the user.** Request location (then "all the time"), notifications (Android 13+) and, if used, activity recognition **before** calling `start()`. Use a package such as `permission_handler`. Without the permissions the engine cannot start the service.
- **Google Play.** Background location and the `location` foreground-service type both need a declaration in Play Console, a user-visible reason, and a prominent in-app disclosure before the permission prompt. Track only when the user expects it.
- **The notification is yours to word.** Set its title, text, icon and color with the [`notification` map](#the-notification-map-android) so users understand why it is there.
- **Starting from the background can be refused.** Android 12+ blocks some background starts of foreground services. The engine falls back to a retry and reports it through `onError`, but start tracking from a visible screen whenever you can.

## Usage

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

### Configuration reference

`configure` and `setConfig` take a plain map. The Rust core validates it: **unknown keys or wrong types throw and change nothing**, and a `null` value resets that key to its default. `getConfig()` returns the full config in effect. Types are Dart types (`Float` is `double`, `Int` and `Int64` are `int`, `Bool` is `bool`). Four removed legacy keys (`backgroundDesiredAccuracy`, `batteryLowMultiplier`, `gzipRequests`, `thermalGovernorEnabled`) are accepted and ignored. Keys that only apply to iOS are marked *iOS only* and have no effect on Android.


#### Tracking, Filtering and Power

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `desiredAccuracy` | `String` | `"high"` | `"high"`, `"medium"`, `"low"`, `"passive"`. Shared across foreground and background while `MOVING`. When `"medium"` (`Balanced`) and offline, automatically escalates to duty-cycled `High` (an interval of `6 s` or shorter walking, `4 s` or shorter in a vehicle). |
| `locationUpdateIntervalMs` | `int` | `5000` | `>= 0`. Target interval (ms) between fixes while `MOVING`. |
| `distanceFilter` | `double` | `10.0` | `>= 0`. Base minimum distance (metres) between fixes while `MOVING`. |
| `locationTimeoutMs` | `int` | `15000` | `> 0`. Timeout (ms) for single-fix one-shot requests (`getCurrentLocation` on Android `GmsBackend`, `requestLocation()` on iOS `CoreLocationBackend`). |
| `directGps` | `bool` | `false` | *Android only, new: measure it on your phones before relying on it.* On a trip in high accuracy, read the GPS chip directly while it gives good points (3 in a row, accurate to 25 m or better). Google Play services starts every trip, and takes over again when the chip is silent, poor or off. Much less CPU work than Play services in high accuracy. Used only for update intervals of 10 s or less, and Play services then sends its points one by one instead of in batches. |
| `disableElasticity` | `bool` | `false` | When `false`, distance filter grows automatically with speed (`elasticityMultiplier` per 5 m/s step). |
| `elasticityMultiplier` | `double` | `1.0` | Multiplier for speed-based distance filter growth. |
| `stationaryRadius` | `double` | `25.0` | `>= 0`. Radius (metres) defining parked/stationary dwell. (OS geofence floor is 100 m on iOS, 100 m primary + 6-ring mesh on Android.) |
| `stopTimeoutMs` | `int` | `120000` | `>= 0`. Time (ms) inside `stationaryRadius` before `MOVING -> STATIONARY`. |
| `speedJumpFilter` | `double` | `300.0` | Speed (m/s) above which implausible GPS jumps are dropped (tightened by `PipelinePolicy::recommended()`). |
| `maxAccuracy` | `double` | `100.0` | `> 0`. Fixes with horizontal accuracy worse than this (metres) are rejected. When `< 100`, initial `start()` check-in uses `High` priority so indoor Wi-Fi fixes are not dropped. |
| `allowIdenticalLocations` | `bool` | `false` | Keep consecutive fixes with identical coordinates. |
| `skipStationaryFixes` | `bool` | `true` | While `STATIONARY`, route fixes inside `stationaryRadius` to `onStillFix` without persisting/uploading. |
| `heartbeatIntervalMs` | `int` | `0` | `>= 0` (`0` = off). Optional stationary heartbeat interval (sends adaptive wake probes while stationary). |
| `fixOnForeground` | `bool` | `false` | Take a one-shot fix when app enters foreground. |
| `preventSuspend` | `bool` | `true` | `true` keeps a low-power stationary keepalive active (iOS `ThreeKilometers` keepalive; Android `Departure Burst` / slow `BALANCED` keepalive); `false` enters `Passive Sleep` while stationary (iOS stops updates, hides blue pill, ~100 m geofence wake). Legacy alias `stationaryPassiveSleep` is accepted with inverted polarity. |
| `enableActivityRecognition` | `bool` | `false` | Opt-in to OS activity transitions (`ActivityTransition` / Core Motion); when `false`, motion state uses GPS speed fallback. |
| `triggerActivities` | `List<String> \| String` | `[]` | Moving activities allowed to wake `STATIONARY -> MOVING` (empty = allow all). Accepts a JSON array or comma-separated string (`ON_FOOT`/`WALKING`, `RUNNING`, `ON_BICYCLE`/`CYCLING`, `IN_VEHICLE`/`DRIVING`; aliases normalize to canonical names). |
| `enableSignificantMotion` | `bool` | `true` | Android: enables hardware `Sensor.TYPE_SIGNIFICANT_MOTION` (`sns_smd`) Doze wakeup while `STATIONARY`. |
| `enableHeadless` | `bool` | `false` | Android: when `true` and UI is not foregrounded, dispatches headless events (`location`, `stillfix`, `statechange`, `activitychange`, `sync`, `authfailed`, `error`, `notificationaction`, `terminate`) via explicit package-scoped broadcast `com.core.bglocation.HEADLESS_EVENT` + optional `BgEngine.HeadlessCallback` (ignored on iOS). |
| `disableStopDetection` | `bool` | `false` | When `true`, suppresses `MOVING -> STATIONARY` transitions (ideal for active-delivery mode). |
| `stopOnStationary` | `bool` | `false` | When `true`, transitioning `MOVING -> STATIONARY` automatically calls `stop()`. |
| `startOnBoot` | `bool` | `true` | Android: `BootReceiver` restarts tracking after reboot when previously enabled. |
| `stopOnTerminate` | `bool` | `false` | When `true`, swiping/terminating the app stops tracking instead of continuing in the background. iOS: also applied when the next process starts, because iOS often ends a suspended app without `willTerminate`; any process end (swipe, memory kill, crash, reboot) therefore leaves tracking off until `start()`. |
| `logLevel` | `String` | `"warn"` | `"off"`, `"error"`, `"warn"`, `"info"`, or `"debug"`. |
| `debug` | `bool` | `false` | Enables verbose diagnostic capture (such as raw-location `files/audit.log` on Android / `audit.log` on iOS); keep `false` in production. |

#### Persistence

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `persist` | `bool` | `true` | `false` = deliver `onLocation` callback only (nothing written to `outbox.db` or synced). |
| `maxDaysToPersist` | `int` | `7` | `>= 0` (`0` = keep forever). Auto-prunes older unsent rows every 50 inserts, and at once when lowered at runtime via `setConfig`. |
| `maxRecordsToPersist` | `int` | `10000` | `>= 0` (`0` = unlimited). Prunes the oldest unlocked rows when exceeded (checked every 50 inserts, so up to ~10,049 rows; at once when lowered at runtime). An offline ride at 4 s stored about 500 rows an hour, so this is about 20 hours of offline riding; it depends on your interval and distance filter: older unsent rows are dropped and reported via `onError("store", "pruned N unsent row(s) ...")`. Raising a limit never deletes. An installed app keeps the limit it saved (`1000` with engines 1.3.0 to 1.5.1) unless it sets this key. For long offline rides also set `batchSync: true`: without it a backlog is uploaded one row per request. |

#### HTTP Sync, Batching and Compression

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `url` | `String` | `""` | Upload endpoint URL. Empty string disables HTTP sync. |
| `autoSync` | `bool` | `true` | Trigger uploads automatically when fixes are persisted / on stop / on network recovery. |
| `autoSyncThreshold` | `int` | `0` | Queued rows needed to trigger an automatic sync (`0` or `1` = every fix at once). |
| `batchSync` | `bool` | `false` | `true`: the root property is always a JSON array (one row for a live fix, up to `maxBatchSize` for a backlog) and `X-Idempotency-Key` is sent. `false`: a single object per request, so a backlog drains one row per request. |
| `maxBatchSize` | `int` | `-1` | Max rows per HTTP batch (`<= 0` = all up to hard cap `1000`). 100 rows ≈ 35–40 KB. |
| `backgroundBatchThreshold` | `int` | `0` | `>= 0`. `0` = no waiting in background (every fix uploads at once). Above `0` with `batchSync = true`: background fixes wait for this many pending rows (opt-in battery saving; on low battery / Low Power Mode raised to at least 25 rows / 120 s). |
| `backgroundBatchMaxAgeMs` | `int` | `45000` | `>= 0`. Only used when `backgroundBatchThreshold > 0`: max age (ms) of the oldest pending row before flushing an incomplete background batch (`0` = count only). |
| `method` | `String` | `"POST"` | `"POST"`, `"PUT"`, or `"PATCH"`. |
| `httpRootProperty` | `String` | `"location"` | Top-level JSON property wrapping the location object or array. |
| `httpTimeoutMs` | `int` | `60000` | `> 0`. Foreground HTTP timeout (ms); background requests are automatically clamped to `10000 ms`. |
| `disableAutoSyncOnCellular` | `bool` | `false` | Defer automatic sync until Wi-Fi/unmetered network is available. |
| `maxRetryCount` | `int` | `5` | `>= 0` (`0` = never quarantine). Quarantines a repeatedly failing batch so healthy newer rows are not blocked. |

#### Payload and Auth

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `payloadFormat` | `String` | `"native"` | `"native"` or `"transistor"` (TransistorSoft's key names). |
| `timestampFormat` | `String` | `"iso"` | `"iso"` (UTC ISO-8601) or `"epoch"` (Unix ms). |
| `headers` | `Map<String, String>` | `{}` | Extra HTTP headers sent on every upload. |
| `params` | `Map<String, Any>` | `{}` | Extra top-level JSON fields merged into the upload body (cannot overwrite `httpRootProperty`). |
| `extras` | `Map<String, Any>` | `{}` | Extra per-location JSON fields merged into each fix. The engine adds its own keys to some rows: after a relaunch, the first row 150 m or more from the last stored row gets `"gap":"estimated"` and `"gap_m"` (straight-line metres not tracked, not in `odometer`); on iOS, `"departed_at_ms"` (when Core Motion history says the phone started moving) goes on the first row after a parked relaunch when motion access is already granted. |
| `locationTemplate` | `String?` | `null` | Custom JSON template string with `<%= field %>` placeholders. |
| `accessToken` | `String?` | `null` | Sent as `Authorization: Bearer <token>`. |
| `refreshToken` | `String?` | `null` | Sent to `refreshUrl` when server responds with `refreshStatusCodes`. |
| `refreshUrl` | `String?` | `null` | Token refresh endpoint returning JSON with `access_token` (and optional `refresh_token`). |
| `refreshStatusCodes` | `int` | `401` | HTTP status code that triggers automatic token refresh. |

#### Wake and Android Notification

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `enableWake` | `bool` | `false` | Accept incoming `"type": "wake"` silent pushes. |
| `wakeUrl` | `String?` | `null` | Server endpoint used by Android `sendWake`. |
| `wakeIntervalMs` | `int` | `1000` | `>= 0` (`0` = inherit `locationUpdateIntervalMs`). Target interval (ms) while a wake Live Boost is active. |
| `wakeDistanceFilter` | `double` | `3.0` | `>= 0`. Minimum distance (metres) while a wake Live Boost is active. |
| `wakeBatchMaxAgeMs` | `int` | `0` | `0` or `1000...30000`. Upload pacing window (ms) while a wake Live Boost is active: `0` uploads every fix at once; e.g. `4000` sends 1 to 3 fixes per request or every 4 s, keeping full route history. |
| `notificationChannelId` | `String` | `"bg_location"` | Android foreground notification channel ID (ignored on iOS). |
| `notificationTitle` | `String` | `"Location active"` | Android foreground notification title (ignored on iOS). |
| `notificationText` | `String` | `"Background location is running"` | Android foreground notification text (ignored on iOS). |
| `notificationSmallIcon` | `int` | `0` | Android drawable resource ID (ignored on iOS). |
| `notificationSmallIconName` | `String` | `""` | *Android only.* Icon by name: `"drawable/name"` or `"mipmap/name"`. Wins over `notificationSmallIcon`. Prefer it: a resource ID can change with every build of your app, and the config is stored. |
| `notificationLargeIcon` | `String` | `""` | *Android only.* Large icon by name, same form (`""` = none). |
| `notificationColor` | `String` | `""` | *Android only.* Accent color, `#RRGGBB` or `#AARRGGBB` (`""` = the system's). |
| `notificationChannelName` | `String` | `""` | *Android only.* Channel name shown in the phone's settings. `""` = `Location Tracking` for a new channel; an existing channel keeps its name. |
| `notificationPriority` | `String` | `"low"` | *Android only.* `min`, `low`, `default`, `high` or `max`. Read only when the channel is created, so a new priority needs a new `notificationChannelId`. A channel the SDK creates never makes a sound. `min` acts as `low`, because Android adds a notice of its own when a tracking notification sits on a minimum channel. |
| `notificationSticky` | `bool` | `true` | *Android only.* The user cannot dismiss the notification: Android 13 and older block the swipe, Android 14+ allows it and the SDK posts the notification again. `false` lets a swipe remove it on Android 13+ until the service starts or `start()` is called again; Android 12 and older never allow the swipe. Tracking runs the same either way. |
| `notificationLayout` | `String` | `""` | *Android only.* Name of a layout file in your app's `res/layout` (`""` = standard look). |
| `notificationStrings` | `Map<String, String>` | `{}` | *Android only.* Texts for that layout: `TextView` id to text (at most 32). |
| `notificationActions` | `List<String>` | `[]` | *Android only.* `Button` ids in that layout (at most 32). A press reaches `onNotificationAction(id)`. |
| `terminateNotificationTitle` | `String` | `""` | *iOS only.* iOS: title of a local notification shown when the user swipes the app away while tracking (`""` = none). The SDK never asks for notification permission; without the host's permission it is skipped and `swipe_away_notify skipped` is logged. Ignored on Android. |
| `terminateNotificationText` | `String` | `""` | *iOS only.* iOS: body of that swipe-away notification. |

#### The `notification` map (Android)
All notification settings can also be sent as one map with TransistorSoft's names: `title`, `text`, `color`, `channelId`, `channelName`, `smallIcon`, `largeIcon`, `priority`, `sticky`, `layout`, `strings`, `actions`. Only the fields you send change, and `null` resets a field (or all of them, for `notification: null`). `getConfig()` returns the flat `notification...` keys above. If one update has both forms of a setting, the flat key wins. A change shows at once while tracking runs.

```dart
await bg.setConfig({
  'notification': {
    'title': 'On shift',
    'text': 'Recording your trips',
    'smallIcon': 'drawable/ic_notify',
    'color': '#1E88E5',
    'layout': 'my_notification',
    'strings': {'driver_name': 'Dara'},
    'actions': ['button_end_shift'],
  },
});
bg.onNotificationAction.listen((id) => print('pressed: $id'));
```

- **`sticky` differs from TransistorSoft's.** Theirs (default `false`) chooses between showing the notification always or only while moving. Here it is always shown while tracking runs, because hiding it means giving up the foreground service that keeps tracking alive. `sticky` (default `true`) says whether the user is kept from dismissing it.
- **Custom layout.** Use only views Android allows in notifications (`LinearLayout`, `RelativeLayout`, `FrameLayout`, `TextView`, `ImageView`, `Button`, ...). These view ids are filled in for you: `applicationName`, `notificationTitle`, `notificationText`, `notificationSmallIcon`, `notificationLargeIcon`. `actions` need a layout; without one there are no buttons.
- **Shrunk release builds** can drop resources that only the config names. Keep them with a `tools:keep` rule, for example `res/raw/keep.xml`: `<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/ic_notify,@layout/my_notification" />`.
- **A wrong name never stops tracking.** The default look is used and `onError("notification", ...)` says what is wrong, once per process.
- A press reaches Dart only while a Flutter engine is running; it is not kept for later. For a button that must work with the app closed, set `enableHeadless: true` and handle `notificationaction` in a native `BroadcastReceiver`.

#### Example presets

Driver, delivery or ride-hail app: instant check-in, cool cruising, precise when someone is watching.

```dart
await bg.configure({
  'url': 'https://api.example.com/locations',
  'desiredAccuracy': 'medium',
  'locationUpdateIntervalMs': 5000,
  'distanceFilter': 10,
  'maxAccuracy': 50,
  'stationaryRadius': 30,
  'stopTimeoutMs': 180000,
  'batchSync': true,
  'maxBatchSize': 100,
  'preventSuspend': true,
});
```

Continuous route recording (workout or survey): set `'desiredAccuracy': 'high'`, `'distanceFilter'` to `5` to `10`, and `'batchSync': true`.

Authenticated uploads: call `setAuthTokens(accessToken: ..., refreshToken: ...)`. The engine sends `Authorization: Bearer <token>` and refreshes through `refreshUrl` when the server answers `refreshStatusCodes`.

> The wake keys (`enableWake`, `wakeUrl`, ...) belong to the engine's FCM live-tracking feature, which this plugin does not wire up yet.

### Reading data

```dart
final fixes = await bg.getLocations(limit: 100); // newest first, so sort by timestamp to draw a trail
final stored = await bg.getCount();
final metres = await bg.getOdometer();
await bg.sync();                // upload now
await bg.destroyLocations();    // delete everything stored
```

### Events

`bg.events` is every event in order, and typed streams pick one kind: `onLocation`, `onStillFix`, `onStateChange`, `onActivityChange`, `onSync`, `onAuthorizationFailed`, `onLocationServicesChanged`, `onNotificationAction`, `onError`.

Events reach Dart **only while a Flutter engine is attached**. When the app is closed, tracking carries on natively and the fixes are stored, so read them back with `getLocations` when the app opens.

### Battery optimisation (Android)

On many phones the system throttles background work. Check `isIgnoringBatteryOptimizations()` and, if it is `false`, explain why and call `openBatteryOptimizationSettings()`. It opens the system list, where the user sets the app to "Don't optimize".

## Android release builds

Flutter release builds run R8. The engine's AAR ships the required consumer rules, so no extra ProGuard setup is needed.

## Limitations

- Android needs a device with Google Play services; an emulator or simulator needs a mock route.
- iOS: see [iOS limits](#ios-limits).
- Dart code does not run in the background. Do background work natively, or read the stored fixes when the app opens.
