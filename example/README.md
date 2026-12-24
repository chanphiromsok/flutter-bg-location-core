# bg_location_core example

Records your trail in the background and draws it on a map, on Android and iOS.

```sh
flutter run --release
```

Android builds need Java 21 or newer, for the map. The one inside Android Studio is fine.

On an iPhone, first open `ios/Runner.xcworkspace` in Xcode and choose your own team under Signing.

1. Tap **LET'S ROLL**. Allow location "all the time" ("Always" on iOS), and motion ("Physical activity" on Android).
2. Turn the screen off and go for a trip.
3. Open the app again: the line shows the latest trip, including what was recorded while the app was closed.

- **Arrow:** your position and direction. It glides between points, about one point behind. When the phone is parked it becomes a dot inside a dashed circle of 100 m: roughly the fence the engine uses to notice that you leave.
- **Location button:** moves the map back to you and keeps following. Moving the map by hand stops that.
- **Settings button:** accuracy, how often a point is taken, when a trip ends, an upload address, activity recognition, and **Share report**.
- **Top right:** switches between high accuracy (GPS) and medium (less battery).

It starts with medium accuracy, a point at most every 5 s and after 15 m, and a trip ends after 1 minute of standing still.

Points stay on the phone unless you enter an upload address. The map tiles come from openfreemap.org, and the font for Khmer names from cdn.jsdelivr.net.

This app switches on the engine's `debug` log, which holds every position and stays on the phone. **Share report** makes a copy without locations. Keep `debug` off in your own app.

The code: `lib/features/tracking/screens` connects the plugin's events to the numbers (`state`, `widgets`) and to the map (`map`).
