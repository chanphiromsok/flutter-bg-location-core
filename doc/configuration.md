# Configuration

[Back to the README](../README.md)

`BgEngine.setConfig` takes a plain map. The Rust core validates it: **unknown keys or wrong types throw and change nothing**, and a `null` value resets that key to its default. `BgEngine.getConfig()` returns the full config in effect. Types are Dart types (`Float` is `double`, `Int` and `Int64` are `int`, `Bool` is `bool`). Four removed legacy keys (`backgroundDesiredAccuracy`, `batteryLowMultiplier`, `gzipRequests`, `thermalGovernorEnabled`) are accepted and ignored. Keys that only apply to iOS are marked *iOS only* and have no effect on Android.

| Section | For |
| --- | --- |
| [Presets](#presets) | Ready-made settings to start from |
| [Tracking, filtering and power](#tracking-filtering-and-power) | How often and how precisely points are taken, and when a trip ends |
| [Persistence](#persistence) | How long points are kept |
| [HTTP sync, batching and compression](#http-sync-batching-and-compression) | Uploads |
| [Payload and auth](#payload-and-auth) | What an upload looks like, tokens |
| [Wake and Android notification](#wake-and-android-notification) | The tracking notification; see also [The notification](notification.md) |

## Presets

Driver, delivery or ride-hail app: instant check-in, cool cruising, precise when someone is watching.

```dart
await BgEngine.setConfig({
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

Authenticated uploads: call `BgEngine.setAuthTokens(accessToken: ..., refreshToken: ...)`. The engine sends `Authorization: Bearer <token>` and refreshes through `refreshUrl` when the server answers `refreshStatusCodes`.

> The wake keys (`enableWake`, `wakeUrl`, ...) belong to the engine's FCM live-tracking feature, which this plugin does not wire up yet.

## Tracking, Filtering and Power

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `desiredAccuracy` | `String` | `"high"` | `"high"`, `"medium"`, `"low"`, `"passive"`. Shared across foreground and background while `MOVING`. When `"medium"` (`Balanced`) and offline, automatically escalates to duty-cycled `High` (an interval of `6 s` or shorter walking, `4 s` or shorter in a vehicle). |
| `locationUpdateIntervalMs` | `int` | `5000` | `>= 0`. Target interval (ms) between fixes while `MOVING`. |
| `distanceFilter` | `double` | `10.0` | `>= 0`. Base minimum distance (metres) between fixes while `MOVING`. |
| `locationTimeoutMs` | `int` | `15000` | `> 0`. Timeout (ms) for single-fix one-shot requests (`getCurrentLocation` on Android `GmsBackend`, `requestLocation()` on iOS `CoreLocationBackend`). |
| `directGps` | `bool` | `false` | *Android only, new: measure it on your phones before relying on it.* On a trip in high accuracy, read the GPS chip directly while it gives good points (3 in a row, accurate to 25 m or better). Google Play services starts every trip, and takes over again when the chip is silent, poor or off. Much less CPU work than Play services in high accuracy. Used only for update intervals of 10 s or less, and Play services then sends its points one by one instead of in batches. |
| `keepAwakeOnWifi` | `bool` | `true` | *Android only.* Keep the CPU awake while a trip is on Wi-Fi. There the phone uses Wi-Fi positions, and without the GPS chip Android can put the app to sleep until it notices that Wi-Fi is gone, which leaves the start of a ride out. Released when the phone leaves Wi-Fi, parks or stops tracking. Not used on mobile data, on metered Wi-Fi, when the trip uses GPS (`desiredAccuracy: "high"`, offline), with `desiredAccuracy: "passive"`, or in the background with `batchSync` and a `backgroundBatchThreshold` above 0, where points may wait. With `disableStopDetection` a trip never parks, so it can be held for as long as the phone is on Wi-Fi. |
| `preferGpsOverNetwork` | `bool` | `true` | *Android only.* Do not save a Wi-Fi or cell position that is more than about 300 m from where GPS last saw the phone until something backs it: another network position that has moved on, a fence exit that GPS cannot check, or the same one again after a wait. The wait is 1 minute on a trip where GPS is silent, and otherwise 30 minutes, during which the position has to keep coming back. A phone in deep sleep that looks less often than that waits until GPS answers or it moves again. Such a position can be kilometres wrong and still claim 20 m, and saved it draws a jump. A held position is not stored, starts no trip, can put off a stop on a trip without GPS, and shows in the audit log as `network-far-from-gps`. Costs no battery. The price: if the phone really moved while the app did not see it and GPS cannot answer, the new place is saved only after that wait. |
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

## Persistence

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `persist` | `bool` | `true` | `false` = deliver `onLocation` callback only (nothing written to `outbox.db` or synced). |
| `maxDaysToPersist` | `int` | `7` | `>= 0` (`0` = keep forever). Auto-prunes older unsent rows every 50 inserts, and at once when lowered at runtime via `setConfig`. |
| `maxRecordsToPersist` | `int` | `10000` | `>= 0` (`0` = unlimited). Prunes the oldest unlocked rows when exceeded (checked every 50 inserts, so up to ~10,049 rows; at once when lowered at runtime). An offline ride at 4 s stored about 500 rows an hour, so this is about 20 hours of offline riding; it depends on your interval and distance filter: older unsent rows are dropped and reported via `onError("store", "pruned N unsent row(s) ...")`. Raising a limit never deletes. An installed app keeps the limit it saved (`1000` with engines 1.3.0 to 1.5.1) unless it sets this key. For long offline rides also set `batchSync: true`: without it a backlog is uploaded one row per request. |

## HTTP Sync, Batching and Compression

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
| `httpTimeoutMs` | `int` | `60000` | `1000` to `300000`. HTTP timeout (ms). A request never takes longer than `15000 ms` with the app open, or `10000 ms` (Android) / `8000 ms` (iOS) in the background, whatever this says. |
| `disableAutoSyncOnCellular` | `bool` | `false` | Defer automatic sync until Wi-Fi/unmetered network is available. |
| `maxRetryCount` | `int` | `5` | `>= 0` (`0` = never quarantine). Quarantines a repeatedly failing batch so healthy newer rows are not blocked. |

## Payload and Auth

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `payloadFormat` | `String` | `"native"` | The key names used in an upload. Keep `"native"`. |
| `timestampFormat` | `String` | `"iso"` | `"iso"` (UTC ISO-8601) or `"epoch"` (Unix ms). |
| `headers` | `Map<String, String>` | `{}` | Extra HTTP headers sent on every upload. |
| `params` | `Map<String, Any>` | `{}` | Extra top-level JSON fields merged into the upload body (cannot overwrite `httpRootProperty`). |
| `extras` | `Map<String, Any>` | `{}` | Extra per-location JSON fields merged into each fix. The engine adds its own keys to some rows: after a relaunch, the first row 150 m or more from the last stored row gets `"gap":"estimated"` and `"gap_m"` (straight-line metres not tracked, not in `odometer`); on iOS, `"departed_at_ms"` (when Core Motion history says the phone started moving) goes on the first row after a parked relaunch when motion access is already granted. |
| `locationTemplate` | `String?` | `null` | Custom JSON template string with `<%= field %>` placeholders. |
| `accessToken` | `String?` | `null` | Sent as `Authorization: Bearer <token>`. |
| `refreshToken` | `String?` | `null` | Sent to `refreshUrl` when server responds with `refreshStatusCodes`. |
| `refreshUrl` | `String?` | `null` | Token refresh endpoint returning JSON with `access_token` (and optional `refresh_token`). |
| `refreshStatusCodes` | `int` | `401` | HTTP status code that triggers automatic token refresh. |

## Wake and Android Notification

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
