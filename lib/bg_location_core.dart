/// Headless background location tracking, powered by the shared Rust core.
///
/// This package only forwards: the tracking logic runs natively (and keeps running with no Dart
/// code alive). The native engine starts with the process, so tracking resumes after a reboot or a
/// system relaunch even before Flutter loads.
library;

import 'package:flutter/foundation.dart';

import 'src/messages.g.dart';

export 'src/messages.g.dart'
    show
        ActivityChangeEvent,
        AuthorizationFailedEvent,
        BgEvent,
        ErrorEvent,
        LocationEvent,
        LocationServicesEvent,
        LocationRecord,
        NotificationActionEvent,
        StateChangeEvent,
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

/// Entry point. Use [BgLocation.instance].
class BgLocation {
  /// Creates an instance. Tests can pass fakes; apps should use [instance].
  @visibleForTesting
  BgLocation({BgLocationHostApi? api, Stream<BgEvent> Function()? events})
    : _api = api ?? BgLocationHostApi(),
      _events = events ?? streamEvents;

  /// The shared instance.
  static final BgLocation instance = BgLocation();

  final BgLocationHostApi _api;
  final Stream<BgEvent> Function() _events;
  Stream<BgEvent>? _shared;

  /// Initialises the engine (safe to call more than once). A non-empty [config] is merged into the
  /// saved config; unknown keys or wrong types throw and change nothing.
  Future<void> configure([Map<String, Object?>? config]) =>
      _api.configure(config);

  /// Starts tracking. The host app must hold the location permissions first.
  Future<void> start() => _api.start();

  /// Stops tracking.
  Future<void> stop() => _api.stop();

  /// Whether tracking is switched on.
  Future<bool> isEnabled() => _api.isEnabled();

  /// The engine's current state.
  Future<EngineState> state() async => EngineState.parse(await _api.getState());

  /// Merges a partial config; a `null` value resets that key to its default.
  Future<void> setConfig(Map<String, Object?> partial) =>
      _api.setConfig(partial);

  /// The full config in effect.
  Future<Map<String, Object?>> getConfig() => _api.getConfig();

  /// Sets the tokens used to upload (and refresh).
  Future<void> setAuthTokens({String? accessToken, String? refreshToken}) =>
      _api.setAuthTokens(accessToken, refreshToken);

  /// Uploads the stored locations now.
  Future<void> sync() => _api.sync();

  /// Stored locations, **newest first**, in pages of [limit] starting at [offset].
  Future<List<LocationRecord>> getLocations({
    int limit = 100,
    int offset = 0,
  }) => _api.getLocations(limit, offset);

  /// How many locations are stored.
  Future<int> getCount() => _api.getCount();

  /// Deletes all stored locations and returns how many were removed.
  Future<int> destroyLocations() => _api.destroyLocations();

  /// Metres travelled since the last [resetOdometer].
  Future<double> getOdometer() => _api.getOdometer();

  /// Resets the odometer to zero.
  Future<void> resetOdometer() => _api.resetOdometer();

  /// Tells the engine whether the app is in the foreground (it also tracks this natively).
  Future<void> setForeground(bool isForeground) =>
      _api.setForeground(isForeground);

  /// Whether the app is exempt from battery optimisation (Android). When it is not, the system
  /// may throttle tracking in the background. Always `true` on iOS, which has no such setting.
  Future<bool> isIgnoringBatteryOptimizations() =>
      _api.isIgnoringBatteryOptimizations();

  /// Opens the system battery-optimisation list (Android), where the user can set this app to
  /// "Don't optimize". Does nothing on iOS.
  Future<void> openBatteryOptimizationSettings() =>
      _api.openBatteryOptimizationSettings();

  /// Every event the engine reports, in order.
  Stream<BgEvent> get events => _shared ??= _events().asBroadcastStream();

  /// A fix was stored.
  Stream<LocationRecord> get onLocation => events
      .where((e) => e is LocationEvent)
      .map((e) => (e as LocationEvent).record);

  /// A fix was seen while parked and not stored.
  Stream<LocationRecord> get onStillFix => events
      .where((e) => e is StillFixEvent)
      .map((e) => (e as StillFixEvent).record);

  /// The engine changed state.
  Stream<EngineState> get onStateChange => events
      .where((e) => e is StateChangeEvent)
      .map((e) => EngineState.parse((e as StateChangeEvent).state));

  /// The detected activity changed (`STILL`, `ON_FOOT`, `IN_VEHICLE`, ...).
  Stream<String> get onActivityChange => events
      .where((e) => e is ActivityChangeEvent)
      .map((e) => (e as ActivityChangeEvent).activity);

  /// An upload finished.
  Stream<SyncEvent> get onSync =>
      events.where((e) => e is SyncEvent).cast<SyncEvent>();

  /// The server rejected the tokens.
  Stream<int> get onAuthorizationFailed => events
      .where((e) => e is AuthorizationFailedEvent)
      .map((e) => (e as AuthorizationFailedEvent).status);

  /// The phone's Location switch was turned off (`false`) or on (`true`). While it is off no
  /// fixes arrive, so show it in your UI. Also reported once when tracking starts. Android only:
  /// iOS reports a missing permission through [onError] with the component `authorization`.
  Stream<bool> get onLocationServicesChanged => events
      .where((e) => e is LocationServicesEvent)
      .map((e) => (e as LocationServicesEvent).enabled);

  /// The user pressed a button of the custom notification layout: its view id, as listed in
  /// `notification.actions` (Android). Presses made while no Flutter engine is running are not kept.
  Stream<String> get onNotificationAction => events
      .where((e) => e is NotificationActionEvent)
      .map((e) => (e as NotificationActionEvent).action);

  /// Something failed inside the engine.
  Stream<ErrorEvent> get onError =>
      events.where((e) => e is ErrorEvent).cast<ErrorEvent>();
}
