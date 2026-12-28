/// Headless background location tracking, powered by the shared Rust core.
///
/// This package only forwards: the tracking logic runs natively (and keeps running with no Dart
/// code alive). The native engine starts with the process, so tracking resumes after a reboot or a
/// system relaunch even before Flutter loads.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'src/messages.g.dart';

export 'src/messages.g.dart'
    show
        ActivityChangeEvent,
        AuthorizationFailedEvent,
        BackgroundPowerStatus,
        BgEvent,
        EngineBuildInfo,
        ErrorEvent,
        LocationEvent,
        LocationServicesEvent,
        LocationRecord,
        NotificationActionEvent,
        OemPowerGuidance,
        StateChangeEvent,
        StationaryAnchor,
        StillFixEvent,
        SyncEvent;

/// What the engine is doing.
enum EngineState {
  /// Tracking is off.
  disabled,

  /// Parked: GPS sleeps until the phone moves.
  stationary,

  /// Recording a trail.
  moving;

  /// Parses the native name (`DISABLED`, `STATIONARY`, `MOVING`).
  static EngineState parse(String name) => switch (name.toUpperCase()) {
    'STATIONARY' => EngineState.stationary,
    'MOVING' => EngineState.moving,
    _ => EngineState.disabled,
  };
}

/// The background location engine.
///
/// ```dart
/// await BgEngine.setConfig({'distanceFilter': 10});
/// await BgEngine.start();
/// ```
///
/// There is one engine per app and it starts with the app's process, so there is nothing to create or keep.
abstract final class BgEngine {
  static BgLocationHostApi _api = BgLocationHostApi();
  static Stream<BgEvent> Function() _events = streamEvents;
  static StreamSubscription<BgEvent>? _source;
  static StreamController<BgEvent>? _shared;

  static StreamController<BgEvent> _controller() {
    final existing = _shared;
    if (existing != null && !existing.isClosed) return existing;
    late final StreamController<BgEvent> ctrl;
    ctrl = StreamController<BgEvent>.broadcast(
      onListen: () => _source = _events().listen(
        ctrl.add,
        onError: ctrl.addError,
        onDone: ctrl.close,
      ),
      // With nobody listening, detach the native callback so background fixes never wake Dart.
      onCancel: () {
        _source?.cancel();
        _source = null;
      },
    );
    _shared = ctrl;
    return ctrl;
  }

  /// Replaces the native side with fakes in a test.
  @visibleForTesting
  static void mock({
    required BgLocationHostApi api,
    required Stream<BgEvent> Function() events,
  }) {
    _source?.cancel();
    _source = null;
    _shared = null;
    _api = api;
    _events = events;
  }

  /// Same as [setConfig], and also fine without a [config]. You rarely need it: the engine starts with the app. On an iPhone that
  /// was not unlocked since it started, it keeps the settings until the saved ones can be read, where [setConfig] throws.
  static Future<void> configure([Map<String, Object?>? config]) =>
      _api.configure(config);

  /// Starts tracking. The host app must hold the location permissions first.
  static Future<void> start() => _api.start();

  /// Stops tracking.
  static Future<void> stop() => _api.stop();

  /// Whether tracking is switched on.
  static Future<bool> isEnabled() => _api.isEnabled();

  /// The engine's current state.
  static Future<EngineState> state() async =>
      EngineState.parse(await _api.getState());

  /// Changes some settings, also while tracking runs. The engine saves them, so they are still there after a restart.
  ///
  /// A `null` value resets that key to its default. An unknown key or a wrong type throws and changes nothing.
  static Future<void> setConfig(Map<String, Object?> partial) =>
      _api.setConfig(partial);

  /// Resets every config key back to its default.
  static Future<void> resetConfig() => _api.resetConfig();

  /// The full config in effect.
  static Future<Map<String, Object?>> getConfig() => _api.getConfig();

  /// Sets the tokens used to upload (and refresh).
  static Future<void> setAuthTokens({
    String? accessToken,
    String? refreshToken,
  }) => _api.setAuthTokens(accessToken, refreshToken);

  /// Uploads the stored locations now.
  static Future<void> sync() => _api.sync();

  /// Moves permanently failed (quarantined) uploads back into the active queue, triggers a sync,
  /// and returns how many fixes were requeued.
  static Future<int> retryFailedUploads() => _api.retryFailedUploads();

  /// Stored locations, **newest first**, in pages of [limit] starting at [offset].
  static Future<List<LocationRecord>> getLocations({
    int limit = 100,
    int offset = 0,
  }) => _api.getLocations(limit, offset);

  /// How many locations are stored.
  static Future<int> getCount() => _api.getCount();

  /// Deletes all stored locations and returns how many were removed.
  static Future<int> destroyLocations() => _api.destroyLocations();

  /// Metres travelled since the last [resetOdometer].
  static Future<double> getOdometer() => _api.getOdometer();

  /// Resets the odometer to zero.
  static Future<void> resetOdometer() => _api.resetOdometer();

  /// Coordinates of the current parked anchor, or `null` when moving or disabled.
  static Future<StationaryAnchor?> getStationaryAnchor() =>
      _api.getStationaryAnchor();

  /// Tells the engine whether the app is in the foreground (it also tracks this natively).
  static Future<void> setForeground(bool isForeground) =>
      _api.setForeground(isForeground);

  /// Tells a running engine that runtime permissions changed so Android can immediately re-arm
  /// geofences and activity recognition without calling [stop] and [start]. No-op on iOS.
  static Future<void> onPermissionsUpdated() => _api.onPermissionsUpdated();

  /// Whether the user disabled Precise Location on iOS (`false` on Android).
  static Future<bool> hasReducedAccuracy() => _api.hasReducedAccuracy();

  /// Whether iOS Background App Refresh is enabled (`true` on Android; check
  /// [getBackgroundPowerStatus] on Android).
  static Future<bool> isBackgroundRefreshAvailable() =>
      _api.isBackgroundRefreshAvailable();

  /// Whether the app is exempt from battery optimisation (Android). When it is not, the system
  /// may throttle tracking in the background. Always `true` on iOS, which has no such setting.
  static Future<bool> isIgnoringBatteryOptimizations() =>
      _api.isIgnoringBatteryOptimizations();

  /// Opens the system battery-optimisation list (Android), where the user can set this app to
  /// "Don't optimize". Does nothing on iOS.
  static Future<void> openBatteryOptimizationSettings() =>
      _api.openBatteryOptimizationSettings();

  /// Shows Android's direct "Allow ignoring battery optimisations" dialog when the host app
  /// declares `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` and is not already exempt.
  ///
  /// Returns `true` when the system prompt was opened, or `false` when already exempt, when
  /// the host app did not declare the permission (Google Play restricts it), or on iOS.
  static Future<bool> requestIgnoreBatteryOptimizations() =>
      _api.requestIgnoreBatteryOptimizations();

  /// What the phone's battery settings allow this app to do in the background (Android).
  /// Does not start the engine. Always unrestricted on iOS.
  static Future<BackgroundPowerStatus> getBackgroundPowerStatus() =>
      _api.getBackgroundPowerStatus();

  /// Which battery switches the user should look for in this phone maker's settings (Android).
  static Future<OemPowerGuidance> getOemPowerGuidance() =>
      _api.getOemPowerGuidance();

  /// Opens the phone maker's autostart or battery screen, or else the app's settings page
  /// (Android). `false` when nothing could be opened (including on iOS).
  static Future<bool> launchOemPowerSettings() => _api.launchOemPowerSettings();

  /// Native engine version, git commit SHA, and commit subject stamped at build time.
  static Future<EngineBuildInfo> getBuildInfo() => _api.getBuildInfo();

  /// Every event the engine reports, in order.
  ///
  /// The native side is attached only while something listens: cancel your subscription when your
  /// UI is hidden, and listen again when it returns.
  static Stream<BgEvent> get events => _controller().stream;

  /// A fix was stored.
  static Stream<LocationRecord> get onLocation => events
      .where((e) => e is LocationEvent)
      .map((e) => (e as LocationEvent).record);

  /// A fix was seen while parked and not stored.
  static Stream<LocationRecord> get onStillFix => events
      .where((e) => e is StillFixEvent)
      .map((e) => (e as StillFixEvent).record);

  /// The engine changed state.
  static Stream<EngineState> get onStateChange => events
      .where((e) => e is StateChangeEvent)
      .map((e) => EngineState.parse((e as StateChangeEvent).state));

  /// The detected activity changed (`STILL`, `ON_FOOT`, `IN_VEHICLE`, ...).
  static Stream<String> get onActivityChange => events
      .where((e) => e is ActivityChangeEvent)
      .map((e) => (e as ActivityChangeEvent).activity);

  /// An upload finished.
  static Stream<SyncEvent> get onSync =>
      events.where((e) => e is SyncEvent).cast<SyncEvent>();

  /// The server rejected the tokens.
  static Stream<int> get onAuthorizationFailed => events
      .where((e) => e is AuthorizationFailedEvent)
      .map((e) => (e as AuthorizationFailedEvent).status);

  /// The phone's Location switch was turned off (`false`) or on (`true`). While it is off no
  /// fixes arrive, so show it in your UI. Also reported once when tracking starts. Android only:
  /// iOS reports a missing permission through [onError] with the component `authorization`.
  static Stream<bool> get onLocationServicesChanged => events
      .where((e) => e is LocationServicesEvent)
      .map((e) => (e as LocationServicesEvent).enabled);

  /// The user pressed a button of the custom notification layout: its view id, as listed in
  /// `notification.actions` (Android). Presses made while no Flutter engine is running are not kept.
  static Stream<String> get onNotificationAction => events
      .where((e) => e is NotificationActionEvent)
      .map((e) => (e as NotificationActionEvent).action);

  /// Something failed inside the engine.
  static Stream<ErrorEvent> get onError =>
      events.where((e) => e is ErrorEvent).cast<ErrorEvent>();
}
