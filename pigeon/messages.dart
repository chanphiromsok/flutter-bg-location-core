import 'package:pigeon/pigeon.dart';

// The contract between Dart and the native engine (BgEngine on Android, BGLEngine on iOS).
// After editing, regenerate with:
//   dart run pigeon --input pigeon/messages.dart
//
// Rules this file follows:
//  * the plugin only forwards: all tracking logic lives in the Rust core,
//  * config travels as a plain map and is validated by the Rust `TrackerConfig`,
//  * events mirror BgEngine's callbacks one to one.

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'bg_location_core',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut: 'android/src/main/kotlin/com/core/bg_location/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.core.bg_location'),
    swiftOut:
        'ios/bg_location_core/Sources/bg_location_core/Messages.g.swift',
  ),
)
/// One stored or live location fix.
class LocationRecord {
  LocationRecord({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.speed,
    required this.bearing,
    required this.altitude,
    required this.timestamp,
    required this.isMock,
    required this.batteryLevel,
    required this.batteryCharging,
    required this.motionState,
    required this.odometer,
    this.uuid,
  });

  /// Unique id of the stored fix, or `null` for a live fix not yet stored.
  String? uuid;

  /// Latitude in degrees.
  double latitude;

  /// Longitude in degrees.
  double longitude;

  /// Horizontal accuracy in metres; 0 = unknown.
  double accuracy;

  /// Metres per second; negative = unknown.
  double speed;

  /// Degrees; negative = unknown.
  double bearing;

  /// Altitude in metres.
  double altitude;

  /// Unix time in milliseconds when the fix was taken.
  int timestamp;

  /// Whether the platform flagged the fix as coming from a mock provider.
  bool isMock;

  /// 0.0 to 1.0; -1 = unknown.
  double batteryLevel;

  /// Whether the device was charging when the fix was taken.
  bool batteryCharging;

  /// One of STILL, ON_FOOT, RUNNING, ON_BICYCLE, IN_VEHICLE, UNKNOWN.
  String motionState;

  /// Metres travelled since the last reset.
  double odometer;
}

/// Everything the engine reports. One subclass per BgEngine callback.
sealed class BgEvent {}

/// A fix was stored (`onLocation`).
class LocationEvent extends BgEvent {
  /// Creates the event for a stored [record].
  LocationEvent({required this.record});

  /// The stored fix.
  LocationRecord record;
}

/// A fix inside the stationary radius: not stored (`onStillFix`).
class StillFixEvent extends BgEvent {
  /// Creates the event for a parked [record].
  StillFixEvent({required this.record});

  /// The fix seen while parked (not stored).
  LocationRecord record;
}

/// DISABLED, STATIONARY or MOVING (`onStateChange`).
class StateChangeEvent extends BgEvent {
  /// Creates the event for the new [state].
  StateChangeEvent({required this.state});

  /// The new state name: `DISABLED`, `STATIONARY` or `MOVING`.
  String state;
}

/// The detected activity changed (`onActivityChange`).
class ActivityChangeEvent extends BgEvent {
  /// Creates the event for the new [activity].
  ActivityChangeEvent({required this.activity});

  /// The detected activity, such as `STILL`, `ON_FOOT` or `IN_VEHICLE`.
  String activity;
}

/// An upload finished (`onSync`).
class SyncEvent extends BgEvent {
  /// Creates the event for a finished upload.
  SyncEvent({
    required this.status,
    required this.retryable,
    required this.count,
    this.body,
  });

  /// The HTTP status of the upload, or a negative value for a network failure.
  int status;

  /// Whether the engine will retry this upload later.
  bool retryable;

  /// Number of locations in the batch.
  int count;

  /// The response body, if the server sent one.
  String? body;
}

/// The server rejected the tokens (`onAuthorizationFailed`).
class AuthorizationFailedEvent extends BgEvent {
  /// Creates the event for a rejected token with HTTP [status].
  AuthorizationFailedEvent({required this.status});

  /// The HTTP status the server answered with.
  int status;
}

/// The phone's Location switch was turned off or on (`onLocationServicesChanged`).
/// While it is off no fixes arrive. Also reported once when tracking starts.
class LocationServicesEvent extends BgEvent {
  /// Creates the event for the switch's new state.
  LocationServicesEvent({required this.enabled});

  /// Whether the phone's Location switch is now on.
  bool enabled;
}

/// The user pressed a button of the custom notification layout (`onNotificationAction`).
class NotificationActionEvent extends BgEvent {
  /// Creates the event for the button with view id [action].
  NotificationActionEvent({required this.action});

  /// The button's view id, as listed in `notification.actions`.
  String action;
}

/// Something failed inside the engine (`onError`).
class ErrorEvent extends BgEvent {
  /// Creates the event for an error in [component].
  ErrorEvent({required this.component, required this.message});

  /// The engine part that failed.
  String component;

  /// A human-readable description of the failure.
  String message;
}

/// What the phone's battery settings allow this app to do in the background (Android).
class BackgroundPowerStatus {
  /// Creates a snapshot of the standard Android battery restrictions on this app.
  BackgroundPowerStatus({
    required this.ignoringBatteryOptimizations,
    required this.backgroundRestricted,
    required this.standbyBucket,
    required this.standbyBucketRestricted,
    required this.isUnrestricted,
  });

  /// Exempt from Doze ("Don't optimize" / "Unrestricted").
  bool ignoringBatteryOptimizations;

  /// Battery use is set to "Restricted". Android 9+; `false` before.
  bool backgroundRestricted;

  /// `UsageStatsManager.STANDBY_BUCKET_...`, or -1 when unknown.
  int standbyBucket;

  /// Android put the app into the restricted standby bucket. Android 11+.
  bool standbyBucketRestricted;

  /// Nothing in the standard Android settings holds the app back.
  bool isUnrestricted;
}

/// Where the user finds the battery switches of this phone maker.
class OemPowerGuidance {
  /// Creates manufacturer-specific battery-exemption instructions.
  OemPowerGuidance({
    required this.manufacturerGroup,
    required this.instructions,
  });

  /// The phone maker family, such as `xiaomi` or `generic`.
  String manufacturerGroup;

  /// What the user should switch on, in English.
  String instructions;
}

/// Coordinates of the current parked (stationary) anchor.
class StationaryAnchor {
  /// Creates a stationary anchor at [latitude], [longitude].
  StationaryAnchor({
    required this.latitude,
    required this.longitude,
  });

  /// Latitude in degrees.
  double latitude;

  /// Longitude in degrees.
  double longitude;
}

/// Version and git commit baked into the native engine at build time.
class EngineBuildInfo {
  /// Creates native engine build metadata.
  EngineBuildInfo({
    required this.version,
    required this.commit,
    required this.commitMessage,
  });

  /// Library release version (e.g. `1.5.5`).
  String version;

  /// Short git commit SHA (e.g. `615e3af`), or `unknown`.
  String commit;

  /// Git commit subject line, or empty when unavailable.
  String commitMessage;
}

/// The commands Dart can send to the native engine.
@HostApi()
abstract class BgLocationHostApi {
  /// Initialises the engine (safe to call again). A non-empty [config] is merged into the
  /// saved one; unknown keys or wrong types throw and change nothing.
  void configure(Map<String, Object?>? config);

  /// Starts tracking. The app must hold the location permissions first.
  void start();

  /// Stops tracking.
  void stop();

  /// Whether tracking is switched on.
  bool isEnabled();

  /// DISABLED, STATIONARY or MOVING.
  String getState();

  /// Merges a partial update; a null value resets that key to its default.
  void setConfig(Map<String, Object?> partial);

  /// Resets all config keys back to their defaults.
  void resetConfig();

  /// The full config in effect.
  Map<String, Object?> getConfig();

  /// Sets the tokens used to upload (and refresh).
  void setAuthTokens(String? accessToken, String? refreshToken);

  /// Uploads stored locations now.
  void sync();

  /// Moves permanently failed (quarantined) fixes back into the upload queue, triggers a sync,
  /// and returns how many fixes were requeued.
  int retryFailedUploads();

  /// Stored locations, newest first, in pages of [limit] from [offset].
  List<LocationRecord> getLocations(int limit, int offset);

  /// How many locations are stored.
  int getCount();

  /// Deletes all stored locations and returns how many were removed.
  int destroyLocations();

  /// Metres travelled since the last reset.
  double getOdometer();

  /// Resets the odometer to zero.
  void resetOdometer();

  /// Coordinates of the current parked anchor, or `null` when moving or disabled.
  StationaryAnchor? getStationaryAnchor();

  /// Tell the engine whether the app is in the foreground (also tracked natively).
  void setForeground(bool isForeground);

  /// Notifies the engine after runtime permissions change (Android: re-arms geofences & activity
  /// recognition without restarting; no-op on iOS).
  void onPermissionsUpdated();

  /// Whether the user disabled Precise Location on iOS (`false` on Android).
  bool hasReducedAccuracy();

  /// Whether iOS Background App Refresh is enabled (`true` on Android; use
  /// [getBackgroundPowerStatus] on Android).
  bool isBackgroundRefreshAvailable();

  /// Whether the app is exempt from battery optimisation (true = tracking is not throttled).
  bool isIgnoringBatteryOptimizations();

  /// Opens the system screen where the user can exempt the app from battery optimisation.
  void openBatteryOptimizationSettings();

  /// Shows Android's direct "Allow ignoring battery optimisations" dialog when the host app
  /// declares `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` and is not already exempt.
  /// Returns `true` when the prompt was launched, `false` otherwise (and on iOS).
  bool requestIgnoreBatteryOptimizations();

  /// The battery restrictions on this app. Does not start the engine.
  BackgroundPowerStatus getBackgroundPowerStatus();

  /// The battery settings instructions for this phone maker.
  OemPowerGuidance getOemPowerGuidance();

  /// Opens the phone maker's autostart or battery screen, or else App Info. False when nothing opened.
  bool launchOemPowerSettings();

  /// Native engine version and git commit stamped at build time. Does not start the engine.
  EngineBuildInfo getBuildInfo();
}

/// The stream of events the native engine sends to Dart.
@EventChannelApi()
abstract class BgLocationEvents {
  /// Every event the engine reports, in order.
  BgEvent streamEvents();
}
