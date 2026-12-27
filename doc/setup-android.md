# Android setup

[Back to the README](../README.md)

Minimum: `minSdk` **26** (Android 8), on a device with Google Play services. The plugin's manifest already declares the permissions, the tracking service and the receivers.

In `android/app/build.gradle.kts`:

```kotlin
android {
    compileSdk = 37 // permission_handler needs it; this package alone does not

    defaultConfig {
        minSdk = 26
    }
}
```

## Foreground service, permissions and Google Play

While it is actively tracking, the engine runs an Android **foreground service of type `location`** and shows a persistent notification. This is what keeps the process alive. Know what that means for your app:

- **Permissions declared by the package:** `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `RECEIVE_BOOT_COMPLETED`, `INTERNET`, `POST_NOTIFICATIONS`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`.
- **Not declared, on purpose:** `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, `SCHEDULE_EXACT_ALARM` (both restricted by Google Play) and `ACTIVITY_RECOGNITION`. Add `ACTIVITY_RECOGNITION` yourself only if you set `enableActivityRecognition`.
- **Your app asks the user.** Request location (then "all the time"), notifications (Android 13+) and, if used, activity recognition **before** calling `start()`. Use a package such as `permission_handler`. Without the permissions the engine cannot start the service.
- **Google Play.** Background location and the `location` foreground-service type both need a declaration in Play Console, a user-visible reason, and a prominent in-app disclosure before the permission prompt. Track only when the user expects it.
- **The notification is yours to word.** Set its title, text, icon and color with the [`notification` map](notification.md) so users understand why it is there.
- **Starting from the background can be refused.** Android 12+ blocks some background starts of foreground services. The engine falls back to a retry and reports it through `onError`, but start tracking from a visible screen whenever you can.

## Battery optimisation

On many phones the system throttles background work—and Android's **Restricted** battery toggle or Restricted App Standby Bucket can still block tracking even when `isIgnoringBatteryOptimizations()` returns `true`. Check `BgEngine.getBackgroundPowerStatus()` (`status.isUnrestricted`), show `BgEngine.getOemPowerGuidance().instructions`, and call `BgEngine.launchOemPowerSettings()` to open the phone maker's AutoStart/battery screen (falling back safely to App Info). If your app is eligible for and declares `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, call `BgEngine.requestIgnoreBatteryOptimizations()` to launch Android's direct one-tap Allow dialog (it returns `false` without throwing when the permission is omitted or already granted). The older `isIgnoringBatteryOptimizations()` and `openBatteryOptimizationSettings()` helpers remain available.

## Release builds

Flutter release builds run R8. The engine's AAR ships the required consumer rules, so no extra ProGuard setup is needed.
