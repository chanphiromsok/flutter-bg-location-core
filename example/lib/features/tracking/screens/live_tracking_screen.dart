import 'dart:async';

import 'package:bg_location_core/bg_location_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../../settings/beta_report.dart';
import '../../settings/settings_sheet.dart';
import '../map/live_map_controller.dart';
import '../map/live_map_layer.dart';
import '../state/tracking_hud_controller.dart';
import '../widgets/map_buttons.dart';
import '../widgets/one_shot_effects.dart';
import '../widgets/permission_intro.dart';
import '../widgets/system_dialog.dart';
import '../widgets/tracking_hud_overlay.dart';

const _channel = 'bg_location_example';

/// What a new install starts with. The engine saves it, and later changes come from the settings.
const _firstConfig = <String, Object?>{
  'desiredAccuracy': 'medium',
  'locationUpdateIntervalMs': 5000,
  'distanceFilter': 15.0,
  'maxAccuracy': 50.0,
  'stationaryRadius': 30.0,
  'stopTimeoutMs': 60000,
  'enableActivityRecognition': true,
  'notificationChannelId': _channel,
  'notificationTitle': 'bg_location_core is recording',
  'notificationText': 'Saving your trail with low battery use',
  // The log a beta report is made from. It stays on the phone; keep it off in a real app.
  'debug': true,
};

/// Connects the engine to the HUD and the map. The engine decides everything; this screen only shows it.
class LiveTrackingScreen extends StatefulWidget {
  const LiveTrackingScreen({super.key});

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen> {
  final _hud = TrackingHudController();
  final _map = LiveMapController();
  final _shockwave = EffectTrigger();
  late final StreamSubscription<BgEvent> _events;
  late final AppLifecycleListener _lifecycle;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _events = BgEngine.events.listen(
      _onEvent,
      onError: (Object e) => _say('$e'),
    );
    _lifecycle = AppLifecycleListener(
      onHide: () => _map.visible = false,
      onShow: () => _map.visible = true,
      onResume: () => _try(_refresh),
    );
    _try(_restore);
  }

  @override
  void dispose() {
    _events.cancel();
    _lifecycle.dispose();
    _map.dispose();
    _hud.dispose();
    _shockwave.dispose();
    super.dispose();
  }

  // ── engine → screen ──

  void _onEvent(BgEvent event) {
    switch (event) {
      case LocationEvent(:final record):
        _showNumbers(record);
        _map.pushFix(lat: record.latitude, lng: record.longitude);
        _try(_refreshCount);
      case StillFixEvent(:final record):
        _showNumbers(record);
        unawaited(
          _map.showPosition(lat: record.latitude, lng: record.longitude),
        );
      case StateChangeEvent(:final state):
        _showPhase(EngineState.parse(state));
      case SyncEvent():
        _try(_refreshCount);
      case ErrorEvent(:final component, :final message):
        _say('$component: $message');
      case LocationServicesEvent(:final enabled):
        if (!enabled) _say('Location is switched off on this phone.');
      case ActivityChangeEvent(:final activity):
        _hud.activity.value = activity;
      case AuthorizationFailedEvent() || NotificationActionEvent():
        break;
    }
  }

  void _showNumbers(LocationRecord fix) => _hud.onFix(
    speedMps: fix.speed,
    accuracyMeters: fix.accuracy,
    odometerMeters: fix.odometer,
  );

  /// Each effect belongs to a change of the phase, so asking the engine again never repeats it.
  void _showPhase(EngineState state) {
    final before = _hud.phase.value;
    final next = _phase(state);
    if (next == before) return;
    _hud.setPhase(next);
    switch (next) {
      case TrackingPhase.moving:
        return _map.onMoving();
      case TrackingPhase.stationary:
        _map.onParked(ended: before == TrackingPhase.moving);
      case TrackingPhase.disabled:
        _map.onStopped();
    }
    // Not when the app just opened, and not in the pocket.
    final onScreen =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (onScreen && before != TrackingPhase.disabled) {
      unawaited(HapticFeedback.mediumImpact());
    }
  }

  static TrackingPhase _phase(EngineState state) => switch (state) {
    EngineState.disabled => TrackingPhase.disabled,
    EngineState.stationary => TrackingPhase.stationary,
    EngineState.moving => TrackingPhase.moving,
  };

  /// The engine may have been recording while this app was closed: show what it has.
  Future<void> _restore() async {
    if ((await BgEngine.getConfig())['notificationChannelId'] != _channel) {
      await BgEngine.setConfig(_firstConfig);
    }
    await _showConfig();
    final trip = currentTrip(await BgEngine.getLocations(limit: 20000));
    if (!mounted) return;
    if (trip.isNotEmpty) {
      _hud.accuracyM.value = trip.last.accuracy.round();
      _hud.activity.value = trip.last.motionState;
      await _map.setRoute(trip.map((r) => (lat: r.latitude, lng: r.longitude)));
    }
    await _refresh();
  }

  Future<void> _showConfig() async {
    final config = await BgEngine.getConfig();
    if (!mounted) return;
    _hud.power.value = (
      low: config['desiredAccuracy'] != 'high',
      seconds: ((config['locationUpdateIntervalMs'] as int? ?? 0) / 1000)
          .round(),
    );
    _hud.uploads.value = (config['url'] as String? ?? '').isNotEmpty;
  }

  Future<void> _refresh() async {
    final state = await BgEngine.state();
    final odometer = await BgEngine.getOdometer();
    if (!mounted) return;
    _hud.setTrip(odometer);
    _showPhase(state);
    await _refreshCount();
  }

  Future<void> _refreshCount() async {
    // Counting reads the database. In the pocket nobody sees it, and coming back refreshes it.
    if (!_map.visible) return;
    final count = await BgEngine.getCount();
    if (mounted) _hud.storedPoints.value = count;
  }

  // ── screen → engine ──

  Future<void> _toggleTracking() async {
    if (_busy) return; // a second tap while the permission dialogs are open
    _busy = true;
    await _try(
      () => _hud.phase.value == TrackingPhase.disabled
          ? _start()
          : BgEngine.stop(),
    );
    await _try(_refresh);
    _busy = false;
  }

  Future<void> _start() async {
    if (!await _askPermissions()) {
      if (!await Permission.locationWhenInUse.isGranted) {
        _say('Location permission is needed to track.', settings: true);
      }
      return;
    }
    // A new trip: the distance and the line start again. Stored points are kept.
    await BgEngine.resetOdometer();
    await _map.setRoute(const []);
    await _map.recenter();
    await BgEngine.start();
    _shockwave.fire();
    unawaited(HapticFeedback.heavyImpact());
  }

  /// Location first, then "all the time" ("Always" on iOS), then motion: the systems show them one by one, in this order.
  ///
  /// Only the first is needed to start. Without "Always" a closed app stops recording; without motion the engine goes by GPS speed.
  Future<bool> _askPermissions() async {
    final wantsMotion =
        (await BgEngine.getConfig())['enableActivityRecognition'] == true;
    final missing =
        !await Permission.locationAlways.isGranted ||
        (wantsMotion && !await _motion.isGranted);
    if (missing) {
      if (!mounted || !await explainPermissions(context, motion: wantsMotion)) {
        return false;
      }
    }
    if (_isAndroid) await Permission.notification.request();
    if (!await Permission.locationWhenInUse.request().isGranted) return false;
    final always = await _requestAlways();
    if (wantsMotion && !await _motion.request().isGranted) {
      // Show in the settings what is really in use.
      await BgEngine.setConfig({'enableActivityRecognition': false});
    }
    if (always || !mounted) return true;
    // The system does not ask a second time, so only its settings help now.
    if (!await offerAlwaysInSettings(context, android: _isAndroid)) return true;
    await openAppSettings();
    return false;
  }

  Future<bool> _requestAlways() async {
    if (await Permission.locationAlways.isGranted) return true;
    // The first question may still be closing.
    await systemDialogClosed(appearsWithin: Duration.zero);
    if (await Permission.locationAlways.request().isGranted) return true;
    await systemDialogClosed();
    return Permission.locationAlways.isGranted;
  }

  Future<List<PermissionState>> _permissionStates() async {
    final always = await Permission.locationAlways.isGranted;
    final inUse = always || await Permission.locationWhenInUse.isGranted;
    final motion = await _motion.isGranted;
    return [
      (
        name: 'Location',
        value: always
            ? 'Always'
            : inUse
            ? 'Only while using'
            : 'Not allowed',
        enough: always,
      ),
      (
        name: _isAndroid ? 'Physical activity' : 'Motion & Fitness',
        value: motion ? 'Allowed' : 'Not allowed',
        enough: motion,
      ),
    ];
  }

  static final _isAndroid = defaultTargetPlatform == TargetPlatform.android;

  /// "Physical activity" on Android, "Motion & Fitness" on iOS.
  static final _motion = _isAndroid
      ? Permission.activityRecognition
      : Permission.sensors;

  /// The engine applies this at once, also in the middle of a trip.
  Future<void> _toggleLowPower() => _try(() async {
    final low = !_hud.power.value.low;
    await BgEngine.setConfig({'desiredAccuracy': low ? 'medium' : 'high'});
    await _showConfig();
  });

  Future<void> _locate() => _try(() async {
    if (await _map.recenter()) {
      if (_hud.phase.value == TrackingPhase.disabled) {
        _say('Your last recorded position. Start a ride for the live one.');
      }
      return;
    }
    // Nothing drawn yet: the last stored point is the best the engine has.
    final last = await BgEngine.getLocations(limit: 1);
    if (last.isEmpty) return _say('No position yet. Start tracking first.');
    await _map.showPosition(
      lat: last.first.latitude,
      lng: last.first.longitude,
    );
  });

  Future<void> _openSettings() => _try(() async {
    final config = await BgEngine.getConfig();
    if (!mounted) return;
    await showSettingsSheet(
      context,
      SettingsSheet(
        config: config,
        onSave: (changes) async {
          if (changes['enableActivityRecognition'] == true) {
            if (!await _motion.request().isGranted) {
              throw _isAndroid
                  ? 'Allow "Physical activity" for this app in the phone settings first.'
                  : 'Allow "Motion & Fitness" for this app in the phone settings first.';
            }
          }
          await BgEngine.setConfig(changes);
          await _showConfig();
        },
        onShareReport: _shareReport,
        permissions: _permissionStates,
        onOpenPhoneSettings: openAppSettings,
      ),
    );
  });

  Future<void> _shareReport() async {
    final report = await writeBetaReport(await BgEngine.getConfig());
    if (report == null) {
      throw 'No log yet. Switch it on above, save, and take a trip first.';
    }
    if (!mounted) return;
    final screen = MediaQuery.sizeOf(context);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(report.path, mimeType: 'text/plain')],
        // An iPad needs a place to point the share window at.
        sharePositionOrigin: Rect.fromLTWH(
          screen.width / 2,
          screen.height / 2,
          1,
          1,
        ),
      ),
    );
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      _say('$e');
    }
  }

  void _say(String message, {bool settings = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          action: settings
              ? const SnackBarAction(
                  label: 'Settings',
                  onPressed: openAppSettings,
                )
              : null,
        ),
      );
  }

  /// Runs once: every later change goes through a [ValueNotifier] or straight to the map.
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        LiveMapLayer(controller: _map, onError: (e) => _say('map: $e')),
        Shockwave(trigger: _shockwave),
        TopHudBar(hud: _hud, onToggleLowPower: _toggleLowPower),
        BottomTelemetryDock(
          hud: _hud,
          buttons: MapButtons(
            following: _map.following,
            onLocate: _locate,
            onSettings: _openSettings,
          ),
          onToggleTracking: _toggleTracking,
        ),
      ],
    ),
  );
}

/// The points of the latest trip, oldest first, out of stored points that come [newestFirst].
///
/// Each point carries the odometer, which starts again at every Start: going back in time it only gets smaller, until the trip
/// before.
@visibleForTesting
List<LocationRecord> currentTrip(List<LocationRecord> newestFirst) {
  final trip = <LocationRecord>[];
  for (final record in newestFirst) {
    if (trip.isNotEmpty && record.odometer > trip.last.odometer) break;
    trip.add(record);
  }
  return trip.reversed.toList();
}
