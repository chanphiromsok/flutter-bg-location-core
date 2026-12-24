# iOS setup

[Back to the README](../README.md)

Minimum: **iOS 16**.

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

## iOS limits

- **A closed app comes back late.** After the user swipes the app away, iOS relaunches it only when it notices a larger move, usually after some hundred metres and sometimes much later. The part in between is missing: the first point after it has `"gap":"estimated"`. No app can avoid this.
- **"Always" and Background App Refresh matter.** With "While Using" only, tracking does not come back after the app is closed. The engine reports both through `onError`.
- **No interval setting in iOS.** `locationUpdateIntervalMs` works by dropping points that arrive too soon.
- **Nothing to show or press.** iOS shows its own location indicator, so the notification settings, `onNotificationAction`, `onLocationServicesChanged` and the battery-optimisation helpers are for Android only. `setForeground` does nothing: the engine follows the app by itself.
