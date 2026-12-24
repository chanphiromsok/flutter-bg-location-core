# The notification (Android)

[Back to the README](../README.md)

All notification settings can also be sent as one map: `title`, `text`, `color`, `channelId`, `channelName`, `smallIcon`, `largeIcon`, `priority`, `sticky`, `layout`, `strings`, `actions`. Only the fields you send change, and `null` resets a field (or all of them, for `notification: null`). `getConfig()` returns the flat `notification...` keys listed in [Configuration](configuration.md#wake-and-android-notification). If one update has both forms of a setting, the flat key wins. A change shows at once while tracking runs.

```dart
await BgEngine.setConfig({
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
BgEngine.onNotificationAction.listen((id) => print('pressed: $id'));
```

- **`sticky`** (default `true`) says whether the user is kept from dismissing the notification. It is always shown while tracking runs, parked or moving, because hiding it means giving up the foreground service that keeps tracking alive.
- **Custom layout.** Use only views Android allows in notifications (`LinearLayout`, `RelativeLayout`, `FrameLayout`, `TextView`, `ImageView`, `Button`, ...). These view ids are filled in for you: `applicationName`, `notificationTitle`, `notificationText`, `notificationSmallIcon`, `notificationLargeIcon`. `actions` need a layout; without one there are no buttons.
- **Shrunk release builds** can drop resources that only the config names. Keep them with a `tools:keep` rule, for example `res/raw/keep.xml`: `<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/ic_notify,@layout/my_notification" />`.
- **A wrong name never stops tracking.** The default look is used and `onError("notification", ...)` says what is wrong, once per process.
- A press reaches Dart only while a Flutter engine is running; it is not kept for later. For a button that must work with the app closed, set `enableHeadless: true` and handle `notificationaction` in a native `BroadcastReceiver`.
