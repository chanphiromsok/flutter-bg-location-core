## 0.3.0-beta.11

* **Fixed (Android):** some trips were noticed late. When the motion sensor woke a parked phone and GPS answered with a good point away from the parked spot, that point could be dropped as a mistake, and the next look at GPS came about 20 seconds later. The engine now asks GPS again at once. The trip starts only when a second point agrees, and the first point is kept as its start. A parked phone that gets many bad GPS points can use a few more GPS looks than before.
* **Not changed on iOS:** a ride can still be noticed late there.
* **Engine 1.5.9** for Android and iOS.

## 0.3.0-beta.10

* **New setting `preferGpsOverNetwork` (Android, on by default):** a Wi-Fi or cell position far from where GPS last saw the phone is no longer saved until something backs it. Such a position can be more than a kilometre wrong and still claim 20 m, which drew a jump and could move the parked spot. After a real move that the app did not see, the first point can be saved a little later. Turn it off with `BgEngine.setConfig({'preferGpsOverNetwork': false})`. iOS accepts and ignores it.
* **Fixed (Android and iOS):** the distance no longer goes back when the system kills the app during a trip. It is now saved together with every point.
* **Less work on Android while Dart does not listen:** the engine no longer builds an event for every point and every finished upload. Points are saved and uploaded as before. With `debug`, `enableHeadless` or (for uploads) `refreshUrl` on, nothing changes.
* **Engine 1.5.8** for Android and iOS.
* **Docs:** the real limits of `httpTimeoutMs`: a request ends after at most 15 s with the app open, and 10 s (Android) or 8 s (iOS) in the background.
* **Example app:** a **Trust GPS over Wi-Fi location** switch in Settings, and the ride stays on the map after the phone killed the app.

## 0.3.0-beta.9

* **New setting `keepAwakeOnWifi` (Android, on by default):** keeps the phone awake while a trip is on Wi-Fi and GPS is off. Without it, Android could sleep through the start of a ride until it noticed that Wi-Fi was gone. Turn it off with `BgEngine.setConfig({'keepAwakeOnWifi': false})`. iOS accepts and ignores it.
* **Engine 1.5.7 rebuilt** from `2da6e36` for Android and iOS. It also notices more rides that start after a short stop, and ends its GPS checks after a stop within 15 minutes. The version number is unchanged; `BgEngine.getBuildInfo()` shows the commit.
* **Example app:** a **Keep awake on Wi-Fi** switch in Settings.

## 0.3.0-beta.8

* **New `BgEngine` methods:**
  * `resetConfig()` puts every config key back to its default.
  * `retryFailedUploads()` moves permanently failed (quarantined) uploads back into the queue, starts a sync and returns how many there were.
  * `getStationaryAnchor()` returns the parked position as a `StationaryAnchor`, or `null` when moving or disabled.
  * `onPermissionsUpdated()` tells a running Android engine that permissions changed, so geofences and activity recognition are set up again without `stop` and `start`. Does nothing on iOS.
  * `hasReducedAccuracy()` reports that Precise Location is off (iOS). Always `false` on Android.
  * `isBackgroundRefreshAvailable()` reports whether Background App Refresh is on (iOS). Always `true` on Android.
* **Engine 1.5.7 rebuilt** from `f15a2d0` for Android and iOS, to expose the methods above. The version number is unchanged; `BgEngine.getBuildInfo()` shows the commit.

## 0.3.0-beta.7

* **Direct Android battery exemption helper:** added `BgEngine.requestIgnoreBatteryOptimizations()` to open Android's one-tap "Let app always run in background?" system dialog when the host app declares `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` and is not already exempt (returns `false` safely without throwing when omitted, already exempt, or on iOS; the plugin manifest does not declare the permission).
* **Example app:**
  * Prompts for battery exemption on launch even when tracking is already active, tries `BgEngine.requestIgnoreBatteryOptimizations()` first before falling back to OEM settings, and wires the Settings **BATTERY** button the same way.
  * Minimal, compact Settings sheet (~60% shorter scroll) with tighter segments, single-line toggles, inline point count, and side-by-side action buttons.

## 0.3.0-beta.6

* **Engine 1.5.7** (was 1.5.6) for Android and iOS (`8c9f7dc`):
  * **Android hotfix:** preserves `RuntimeInvisibleAnnotations` (`@JvmField`, `@NotNull`/`@Nullable`) in the R8-minified release AAR so Kotlin/Flutter callers read `LocationRecord` fields directly (`getfield`) instead of hitting `NoSuchMethodError: getUuid()` on relaunch or live fixes.

## 0.3.0-beta.5

* **Engine 1.5.6** (was 1.5.5) for Android and iOS (`3850096`):
  * **Fewer false mid-trip stops:** slow vehicles creeping forward (Android & iOS) and slow walks (iOS) measure progress from where the stop clock started; a crisp `>= 2 m/s` fix away from an excused walking-silence spot ends the silence excuse cleanly on iOS.
  * **Coarse-only trips & region exits:** indoor trips that receive only coarse fixes now park on their newest coarse fix (and post a stop row) instead of repeatedly departing from the old anchor; region exits right after an undecided look are no longer swallowed.
  * **Upload reliability:** `text/html` server responses without a web page are treated as real server answers instead of captive-portal errors; a stopped Android upload job no longer blocks uploads for 60 s; an upload that hit no network retries as soon as connectivity returns.
  * **Hardened release binaries:** Android AAR internal classes are obfuscated and stripped of `.kt` source names (keeping the public API, `@kotlin.Metadata`, manifest components, `StationaryCheckWorker`, and `WakeReceiver.handle`), Rust panic paths are scrubbed, and the iOS framework is stripped (`~22%` smaller device slice).

## 0.3.0-beta.4

* **Engine 1.5.5** (was 1.5.4) for Android and iOS (`bf8a763`):
  * **iOS parked battery & mid-ride stops:** quieter parked keepalive (`100 m` threshold) and dropped coarse fixes that keep progressing no longer falsely park a moving ride.
  * **Android parked wakeups & IPCs:** unregisters `ACTION_BATTERY_CHANGED` while stationary, skips pure Wi-Fi RSSI ticks in `ConnectivityReceiver`, and reduces parked idle wakeups.
  * **Build metadata:** `BgEngine.getBuildInfo()` reports the bundled engine version, commit SHA, and commit subject on Android and iOS.
* **Android crash fixes:** calling `stop()` followed by `start()` no longer crashes with `ForegroundServiceDidNotStartInTimeException`, and cold starts promote the tracking notification before opening the engine so slow Android 8–10 phones beat the 5 s foreground-service deadline.
* **Android battery-restriction helpers:** `BgEngine.getBackgroundPowerStatus()`, `BgEngine.getOemPowerGuidance()`, and `BgEngine.launchOemPowerSettings()` detect Android's Restricted battery toggle and Restricted App Standby Bucket (even when Doze exemption reports true), give DontKillMyApp-verified instructions across Xiaomi/Redmi/Poco, OPPO/realme/OnePlus, TECNO/Infinix/Itel, vivo/iQOO, Huawei/Honor (including MagicOS `com.hihonor.systemmanager`), Samsung, Asus, and Motorola, and fall back safely to App Info without starting the engine.
* **Battery hygiene:** cancelling the last listener on `BgEngine.events` (or typed streams) now detaches the native callback so background fixes never wake the Dart VM; subscribing again re-attaches cleanly.
* **Example app:** recorded fix dots & inspector card, 100 MB ambient map caching, Pathlight-style live settings & clear-trail controls, and immediate MapLibre teardown on iOS backgrounding/force-quit/memory pressure.

## 0.3.0-beta.3

No code changes since 0.3.0-beta.2.

* README: which problems the package solves, and the limit of each.
* Docs: on Android, `permission_handler` needs `compileSdk` 37.
* The repository moved to https://github.com/chanphiromsok/flutter-bg-location-core.

## 0.3.0-beta.2

* **iOS support** (iOS 16 or newer), with the same Dart API and the same engine 1.5.4 as Android. See [iOS setup](doc/setup-ios.md).
* The iOS engine starts with the app by itself, also when iOS relaunches it in the background. No `AppDelegate` code is needed.
* Works with Swift Package Manager and CocoaPods.
* **Changed: `BgEngine` replaces `BgLocation.instance`.** Write `BgEngine.setConfig(...)` instead of `BgLocation.instance.setConfig(...)`; every method and stream kept its name. Calling `configure` first is no longer needed.
* New example app: one live map with a direction arrow, speed, accuracy and trip distance, plus settings and a report file for beta testers that holds no location.

## 0.3.0-beta.1

Public beta. See [Test the beta](doc/beta-testing.md).

* The plugin has its own public repository: https://github.com/chanphiromsok/flutter-bg-location-core.
* Engine 1.5.4 (was 1.5.3 in 0.2.2).
* Fix: the generated bindings no longer call Android APIs newer than Android 8.
* Fix: Battery Saver never makes the engine take points more often than you configured.
* Fewer alarm changes while moving: the stop timer is no longer set again on every point.
* Smaller native library.
* Docs: corrected how often points are taken offline with `desiredAccuracy: "medium"`.

## 0.2.2

* Engine 1.5.3 (was 1.5.1).
* Notification options as one map, sticky and buttons.
* Fix: keep 10,000 unsent points offline and upload a big backlog without long waits.
* Fix: send the first point of a trip at once when uploads are grouped.
* Fix: notice departures sooner, never park while riding, one stop point per park; feat(android): optional direct GPS.
* fewer system calls per fix, and stop saving settings on every point.

## 0.2.1

* Engine 1.5.1 (was 1.5.0).
* Fix: a silent ride gets GPS before it parks, and a lost fence is confirmed again.

## 0.2.0

* Engine 1.5.0 (was 1.3.0).
* Fix: use GPS when the network is lost in deep sleep, and confirm the parked fence.

## 0.1.1

* Fix: the plugin no longer pins its own Android Gradle Plugin and Kotlin versions in `android/build.gradle.kts`. A second AGP on the classpath broke apps built with a different AGP (`DefaultAndroidSourceSet cannot be cast to AndroidLibrarySourceSet`).

## 0.1.0

First public release (Android only).

* Thin Pigeon bridge over the `bg-location-core` engine 1.3.0 (prebuilt Maven package bundled in the plugin; no engine source).
* The engine starts with the process, so tracking resumes after a reboot, geofence or push relaunch before Flutter loads.
* `configure`, `start`/`stop`, `getState`, `setConfig`/`getConfig`, `setAuthTokens`, `sync`, stored-location queries, odometer.
* Typed event streams: `onLocation`, `onStillFix`, `onStateChange`, `onActivityChange`, `onSync`, `onAuthorizationFailed`, `onLocationServicesChanged`, `onError`.
* `isIgnoringBatteryOptimizations()` and `openBatteryOptimizationSettings()` helpers.
