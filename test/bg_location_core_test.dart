import 'dart:async';

import 'package:bg_location_core/bg_location_core.dart';
import 'package:bg_location_core/src/messages.g.dart' show BgLocationHostApi;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

LocationRecord _fix(double lat) => LocationRecord(
  latitude: lat,
  longitude: 104.9,
  accuracy: 8,
  speed: 5,
  bearing: -1,
  altitude: 0,
  timestamp: 1,
  isMock: false,
  batteryLevel: 0.8,
  batteryCharging: false,
  motionState: 'UNKNOWN',
  odometer: 0,
);

/// Records what the Dart side forwards; the native side is covered by the Android build.
class _FakeApi implements BgLocationHostApi {
  final calls = <String>[];
  Map<String, Object?>? lastConfig;

  @override
  Future<void> configure(Map<String, Object?>? config) async {
    calls.add('configure');
    lastConfig = config;
  }

  @override
  Future<void> start() async => calls.add('start');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<bool> isEnabled() async => true;
  @override
  Future<String> getState() async => 'STATIONARY';
  @override
  Future<void> setConfig(Map<String, Object?> partial) async =>
      lastConfig = partial;
  @override
  Future<void> resetConfig() async => calls.add('resetConfig');
  @override
  Future<Map<String, Object?>> getConfig() async => {'stationaryRadius': 30.0};
  @override
  Future<void> setAuthTokens(String? accessToken, String? refreshToken) async =>
      calls.add('tokens:$accessToken:$refreshToken');
  @override
  Future<void> sync() async => calls.add('sync');
  @override
  Future<int> retryFailedUploads() async {
    calls.add('retryFailedUploads');
    return 4;
  }
  @override
  Future<List<LocationRecord>> getLocations(int limit, int offset) async {
    calls.add('getLocations:$limit:$offset');
    return [_fix(1)];
  }

  @override
  Future<int> getCount() async => 3;
  @override
  Future<int> destroyLocations() async => 3;
  @override
  Future<double> getOdometer() async => 12.5;
  @override
  Future<void> resetOdometer() async => calls.add('resetOdometer');
  @override
  Future<StationaryAnchor?> getStationaryAnchor() async =>
      StationaryAnchor(latitude: 11.55, longitude: 104.91);
  @override
  Future<void> setForeground(bool isForeground) async =>
      calls.add('fg:$isForeground');
  @override
  Future<void> onPermissionsUpdated() async =>
      calls.add('onPermissionsUpdated');
  @override
  Future<bool> hasReducedAccuracy() async => true;
  @override
  Future<bool> isBackgroundRefreshAvailable() async => false;
  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;
  @override
  Future<void> openBatteryOptimizationSettings() async =>
      calls.add('batterySettings');
  @override
  Future<bool> requestIgnoreBatteryOptimizations() async {
    calls.add('requestIgnoreBattery');
    return true;
  }
  @override
  Future<BackgroundPowerStatus> getBackgroundPowerStatus() async =>
      BackgroundPowerStatus(
        ignoringBatteryOptimizations: true,
        backgroundRestricted: true,
        standbyBucket: 45,
        standbyBucketRestricted: true,
        isUnrestricted: false,
      );
  @override
  Future<OemPowerGuidance> getOemPowerGuidance() async => OemPowerGuidance(
    manufacturerGroup: 'xiaomi',
    instructions: 'Enable Autostart',
  );
  @override
  Future<bool> launchOemPowerSettings() async {
    calls.add('oemSettings');
    return true;
  }

  @override
  Future<EngineBuildInfo> getBuildInfo() async => EngineBuildInfo(
    version: '1.5.5',
    commit: '615e3af',
    commitMessage: 'test commit',
  );

  @override
  // ignore: non_constant_identifier_names
  BinaryMessenger? get pigeonVar_binaryMessenger => null;
  @override
  // ignore: non_constant_identifier_names
  String get pigeonVar_messageChannelSuffix => '';
}

void main() {
  late _FakeApi api;
  late StreamController<BgEvent> events;

  setUp(() {
    api = _FakeApi();
    events = StreamController<BgEvent>();
    BgEngine.mock(api: api, events: () => events.stream);
  });

  // close() only completes once someone has listened, so don't wait on it.
  tearDown(() => unawaited(events.close()));

  test('commands are forwarded unchanged', () async {
    await BgEngine.configure({'stationaryRadius': 30});
    await BgEngine.start();
    await BgEngine.setAuthTokens(accessToken: 'a', refreshToken: 'r');
    await BgEngine.sync();
    await BgEngine.setForeground(true);
    await BgEngine.stop();

    expect(api.lastConfig, {'stationaryRadius': 30});
    expect(api.calls, [
      'configure',
      'start',
      'tokens:a:r',
      'sync',
      'fg:true',
      'stop',
    ]);
  });

  test('location services and battery helpers', () async {
    final seen = BgEngine.onLocationServicesChanged.toList();
    events
      ..add(LocationServicesEvent(enabled: false))
      ..add(LocationServicesEvent(enabled: true));
    await events.close();
    expect(await seen, [false, true]);
    expect(await BgEngine.isIgnoringBatteryOptimizations(), isFalse);
    await BgEngine.openBatteryOptimizationSettings();
    expect(api.calls, contains('batterySettings'));
    expect(await BgEngine.requestIgnoreBatteryOptimizations(), isTrue);
    expect(api.calls, contains('requestIgnoreBattery'));

    final power = await BgEngine.getBackgroundPowerStatus();
    expect(power.backgroundRestricted, isTrue);
    expect(power.standbyBucket, 45);
    expect(power.isUnrestricted, isFalse);
    final guidance = await BgEngine.getOemPowerGuidance();
    expect(guidance.manufacturerGroup, 'xiaomi');
    expect(await BgEngine.launchOemPowerSettings(), isTrue);
    expect(api.calls, contains('oemSettings'));
  });

  test('notification button presses arrive as their view id', () async {
    final pressed = BgEngine.onNotificationAction.toList();
    events
      ..add(StateChangeEvent(state: 'MOVING'))
      ..add(NotificationActionEvent(action: 'button_end_shift'));
    await events.close();
    expect(await pressed, ['button_end_shift']);
  });

  test('queries map to Dart types', () async {
    expect(await BgEngine.state(), EngineState.stationary);
    expect(await BgEngine.isEnabled(), isTrue);
    expect(await BgEngine.getCount(), 3);
    expect(await BgEngine.getOdometer(), 12.5);
    expect(
      (await BgEngine.getLocations(limit: 10, offset: 5)).single.latitude,
      1,
    );
    expect(api.calls, contains('getLocations:10:5'));
    expect(await BgEngine.getConfig(), {'stationaryRadius': 30.0});
    expect(await BgEngine.retryFailedUploads(), 4);
    expect(api.calls, contains('retryFailedUploads'));
    await BgEngine.resetConfig();
    expect(api.calls, contains('resetConfig'));
    final anchor = await BgEngine.getStationaryAnchor();
    expect(anchor?.latitude, 11.55);
    expect(anchor?.longitude, 104.91);
    await BgEngine.onPermissionsUpdated();
    expect(api.calls, contains('onPermissionsUpdated'));
    expect(await BgEngine.hasReducedAccuracy(), isTrue);
    expect(await BgEngine.isBackgroundRefreshAvailable(), isFalse);
  });

  test('unknown or empty state names mean disabled', () {
    expect(EngineState.parse('MOVING'), EngineState.moving);
    expect(EngineState.parse('moving'), EngineState.moving);
    expect(EngineState.parse(''), EngineState.disabled);
    expect(EngineState.parse('whatever'), EngineState.disabled);
  });

  test('typed streams pick out their own event and ignore the rest', () async {
    final locations = <double>[];
    final states = <EngineState>[];
    final errors = <String>[];
    final subs = [
      BgEngine.onLocation.listen((r) => locations.add(r.latitude)),
      BgEngine.onStateChange.listen(states.add),
      BgEngine.onError.listen((e) => errors.add('${e.component}:${e.message}')),
    ];

    events
      ..add(LocationEvent(record: _fix(11.5)))
      ..add(StateChangeEvent(state: 'MOVING'))
      ..add(StillFixEvent(record: _fix(99)))
      ..add(ErrorEvent(component: 'sync', message: 'boom'))
      ..add(LocationEvent(record: _fix(11.6)));
    await Future<void>.delayed(Duration.zero);

    expect(locations, [11.5, 11.6]);
    expect(states, [EngineState.moving]);
    expect(errors, ['sync:boom']);
    for (final s in subs) {
      await s.cancel();
    }
  });

  test('cancelling the last listener detaches the source stream, and listening again re-attaches', () async {
    final sources = <StreamController<BgEvent>>[];
    BgEngine.mock(
      api: api,
      events: () {
        final ctrl = StreamController<BgEvent>();
        sources.add(ctrl);
        return ctrl.stream;
      },
    );

    final locations = BgEngine.onLocation;
    final sub1 = locations.listen((_) {});
    final sub2 = BgEngine.onStateChange.listen((_) {});
    expect(sources, hasLength(1));
    expect(sources.single.hasListener, isTrue);

    await sub1.cancel();
    expect(sources.single.hasListener, isTrue);

    await sub2.cancel();
    expect(sources.single.hasListener, isFalse);

    final seen = <double>[];
    final sub3 = locations.listen((r) => seen.add(r.latitude));
    expect(sources, hasLength(2));
    expect(sources.last.hasListener, isTrue);
    sources.last.add(LocationEvent(record: _fix(12.3)));
    await Future<void>.delayed(Duration.zero);
    expect(seen, [12.3]);

    await sub3.cancel();
    expect(sources.last.hasListener, isFalse);
    for (final s in sources) {
      unawaited(s.close());
    }
  });
}
