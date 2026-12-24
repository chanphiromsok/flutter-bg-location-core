# Test the beta

[Back to the README](../README.md)

Phone makers limit background apps in different ways, so what this beta needs most is real trips on many different phones. iOS support is new, so iPhone trips are just as welcome.

1. Run the example app from this repository, or add the plugin to a test app.
   ```sh
   git clone https://github.com/chanphiromsok/flutter-bg-location-core.git
   cd flutter-bg-location-core/example
   flutter run --release
   ```
   On an iPhone, first open `ios/Runner.xcworkspace` in Xcode and choose your own team under Signing.
2. Tap **LET'S ROLL** and allow location "all the time" ("Always" on iOS).
3. Turn the screen off and take a trip of 15 minutes or more. Then stay in one place for 10 minutes.
4. Open the app and look at the line on the map. Look for missing parts, wrong jumps, a late start, or a trip that never ends.
5. [Send a beta report](https://github.com/chanphiromsok/flutter-bg-location-core/issues/new?template=beta-report.yml). "It worked" is useful too. If something went wrong, attach the file from **Settings > Share report** in the app: it is the engine's log without any location, address or token.

## Before you post

**Your location is private. Reports here are public.** Do not post screenshots of the app, because the map shows where you were, and never attach the raw files: `audit.log` holds every position, and `outbox.db` holds positions and login tokens.

The example app sends your points nowhere unless you enter an upload address in its settings. The map downloads tiles for the area you look at from openfreemap.org, and a font for Khmer names from cdn.jsdelivr.net.

## Not tested yet

On a real phone: a whole ride on an iPhone with this plugin (the engine itself has recorded many), Android 8, `directGps` over long trips, and this version's change to the Android stop timer with the screen off. That last one decides when a trip ends, so step 3 matters most.
