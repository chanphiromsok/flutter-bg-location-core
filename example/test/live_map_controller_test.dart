import 'package:bg_location_example/features/tracking/map/live_map_controller.dart';
import 'package:bg_location_example/features/tracking/widgets/fix_inspector_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

/// Records what the controller asks the map to do.
class _FakeMap implements MapLibreMapController {
  final marker = <Map<String, dynamic>>[];
  final route = <Map<String, dynamic>>[];
  final zone = <Map<String, dynamic>>[];
  final camera = <List<dynamic>>[];
  final layerInteractions = <String, bool>{};
  Future<CameraPosition?> Function()? onQueryCamera;

  @override
  Future<void> setGeoJsonSource(String id, Map<String, dynamic> json) async {
    if (id == 'pos-src') marker.add(json);
    if (id == 'route-src') route.add(json);
    if (id == 'zone-src') zone.add(json);
  }

  @override
  Future<bool?> moveCamera(CameraUpdate update) async {
    camera.add(update.toJson() as List<dynamic>);
    return true;
  }

  @override
  Future<bool?> animateCamera(CameraUpdate update, {Duration? duration}) =>
      moveCamera(update);

  @override
  Future<CameraPosition?> queryCameraPosition() async =>
      onQueryCamera != null
      ? onQueryCamera!()
      : const CameraPosition(target: LatLng(51.7, -0.3), zoom: 14);

  /// Sources, layers and the image.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString();
    if (name.contains('addFillLayer') ||
        name.contains('addLineLayer') ||
        name.contains('addCircleLayer') ||
        name.contains('addSymbolLayer')) {
      final layerId = invocation.positionalArguments[1] as String;
      final enabled =
          invocation.namedArguments[#enableInteraction] as bool? ?? true;
      layerInteractions[layerId] = enabled;
    }
    return Future<void>.value();
  }
}

void main() {
  late _FakeMap map;
  late LiveMapController controller;

  Future<void> open(WidgetTester tester) async {
    map = _FakeMap();
    controller = LiveMapController(now: tester.binding.clock.now)
      ..viewport = const Size(400, 800)
      ..attach(map);
    await tester.runAsync(controller.onStyleLoaded);
    controller.pushFix(lat: 51.5, lng: -0.12);
    await tester.pump();
    controller.onMoving();
    await tester.pump();
  }

  /// Where the camera went last, from the "newCameraPosition" update of a button or a phase.
  void expectCameraAt(double lat, double lng) {
    final target = (map.camera.last[1] as Map)['target'] as List;
    expect(target[0], closeTo(lat, 1e-9));
    expect(target[1], closeTo(lng, 1e-9));
  }

  testWidgets('the marker still moves after the app was in the background', (
    tester,
  ) async {
    await open(tester);
    controller.pushFix(lat: 51.5001, lng: -0.12); // the glide has started
    await tester.pump(const Duration(milliseconds: 100));
    controller
      ..visible = false
      ..visible = true;
    await tester.pump();

    map.marker.clear();
    controller.pushFix(lat: 51.5002, lng: -0.12);
    await tester.pump(const Duration(milliseconds: 200));
    expect(map.marker, isNotEmpty);
    controller.dispose();
  });

  testWidgets('nothing is drawn in the background', (tester) async {
    await open(tester);
    controller.visible = false;
    map.marker.clear();
    controller.pushFix(lat: 51.5003, lng: -0.12);
    await tester.pump(const Duration(seconds: 1));
    expect(map.marker, isEmpty);
    controller.dispose();
  });

  testWidgets('the location button goes back to the position', (tester) async {
    await open(tester);
    controller.onUserMove();
    expect(controller.following.value, isFalse);
    expect(await controller.recenter(), isTrue);
    expect(controller.following.value, isTrue);
    expectCameraAt(51.5, -0.12);

    // Also from the overview after a ride.
    controller.onStopped();
    await tester.pump();
    expect(controller.following.value, isFalse);
    expect(await controller.recenter(), isTrue);
    expect(controller.following.value, isTrue);
    expectCameraAt(51.5, -0.12);
    controller.dispose();
  });

  testWidgets('a repeated phase does not move the camera by itself', (
    tester,
  ) async {
    await open(tester);
    controller.onUserMove();
    final before = map.camera.length;
    controller.onMoving(); // the user looks around: leave the map alone
    await tester.pump();
    expect(map.camera.length, before);
    controller.dispose();
  });

  /// The points of the first line in a source, as latitudes.
  List<double> line(Map<String, dynamic> json) => [
    for (final feature in json['features'] as List)
      if ((feature['geometry'] as Map)['type'] == 'LineString')
        for (final point in (feature['geometry'] as Map)['coordinates'] as List)
          (point as List)[1] as double,
  ];

  /// The recorded fix dots in a source, as `(index, lat, lng)`.
  List<({int index, double lat, double lng})> dots(Map<String, dynamic> json) =>
      [
        for (final feature in json['features'] as List)
          if ((feature['properties'] as Map)['kind'] == 'fix')
            (
              index: (feature['properties'] as Map)['index'] as int,
              lat: ((feature['geometry'] as Map)['coordinates'] as List)[1]
                  as double,
              lng: ((feature['geometry'] as Map)['coordinates'] as List)[0]
                  as double,
            ),
      ];

  bool hasSelectedFeature(Map<String, dynamic> json) =>
      (json['features'] as List).any(
        (f) => ((f as Map)['properties'] as Map)['kind'] == 'selected',
      );

  testWidgets('a long route is not sent again for every point', (tester) async {
    await open(tester);
    const step = 0.0002; // 22 m
    await controller.setRoute([
      for (var i = 0; i < 1000; i++) (lat: 51 + i * step, lng: -0.12),
    ]);
    controller.pushFix(lat: 51 + 1000 * step, lng: -0.12);
    map.route.clear();
    for (var i = 1001; i <= 1120; i++) {
      await tester.pump(const Duration(seconds: 1));
      controller.pushFix(lat: 51 + i * step, lng: -0.12);
    }
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(map.route.length, inInclusiveRange(1, 3));

    // Together the two sources are the whole trip, without a gap.
    final old = line(map.route.last), tail = line(map.marker.last);
    expect(tail.first, old.last);
    expect(old.length + tail.length - 1, 1121);
    expect(tail.last, closeTo(51 + 1120 * step, 1e-9));
    controller.dispose();
  });

  testWidgets('moves nobody can see are not drawn', (tester) async {
    await open(tester);
    var lat = 51.5;
    Future<int> framesAt(double metresPerSecond) async {
      map.marker.clear();
      for (var i = 0; i < 5; i++) {
        lat += metresPerSecond * 5 / 111320;
        controller.pushFix(lat: lat, lng: -0.12);
        for (var frame = 0; frame < 75; frame++) {
          await tester.pump(const Duration(milliseconds: 66));
        }
      }
      return map.marker.length;
    }

    final riding = await framesAt(12), walking = await framesAt(1.2);
    expect(riding, greaterThan(250));
    expect(walking, lessThan(riding / 2));
    controller.dispose();
  });

  testWidgets('a new trip in the middle of a glide starts clean', (
    tester,
  ) async {
    await open(tester);
    await tester.pump(const Duration(seconds: 1));
    controller.pushFix(lat: 51.5002, lng: -0.12);
    await tester.pump(const Duration(milliseconds: 100));
    await controller.setRoute(const []);
    await tester.pump(const Duration(seconds: 1));
    expect(line(map.route.last), isEmpty);
    expect(line(map.marker.last), isEmpty);
    controller.dispose();
  });

  testWidgets('an app that starts in the background draws nothing', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await open(tester);
    expect(map.marker, isEmpty);
    expect(map.camera, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    controller.visible = true;
    await tester.pump();
    expect(map.marker, isNotEmpty);
    controller.dispose();
  });

  testWidgets('the map stays warm for short hides and unloads after delay', (
    tester,
  ) async {
    await open(tester);
    controller.visible = false;
    await tester.pump(const Duration(seconds: 30));
    expect(controller.loaded.value, isTrue);

    // Coming back before the delay cancels unload and keeps the map warm.
    controller.visible = true;
    await tester.pump(const Duration(minutes: 3));
    expect(controller.loaded.value, isTrue);

    // Staying hidden past unloadDelay frees MapLibre and saves camera.
    controller.visible = false;
    await tester.pump(const Duration(minutes: 2));
    await tester.pump();
    expect(controller.loaded.value, isFalse);
    controller.pushFix(lat: 51.6, lng: -0.12);

    controller.visible = true;
    expect(controller.loaded.value, isTrue);
    expect(controller.startCamera.target, const LatLng(51.7, -0.3));
    expect(controller.startCamera.zoom, 14);
    final next = _FakeMap();
    controller.attach(next);
    await tester.runAsync(controller.onStyleLoaded);
    expect(line(next.route.last), [51.5, 51.6]);
    controller.dispose();
  });

  testWidgets('on iOS, hiding unloads immediately without waiting for delay', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await open(tester);
    expect(controller.loaded.value, isTrue);

    controller.visible = false;
    expect(controller.loaded.value, isFalse);

    controller.visible = true;
    expect(controller.loaded.value, isTrue);
    controller.dispose();
  });

  testWidgets('unloadNow releases the map immediately (force-quit / memory pressure)', (
    tester,
  ) async {
    await open(tester);
    expect(controller.loaded.value, isTrue);

    controller.visible = false;
    expect(controller.loaded.value, isTrue); // Android keeps warm until delay
    controller.unloadNow();
    expect(controller.loaded.value, isFalse);

    controller.visible = true;
    expect(controller.loaded.value, isTrue);
    controller.dispose();
  });

  testWidgets('deferLoad + seedStartCamera avoids opening at (0, 0)', (
    tester,
  ) async {
    final deferred = LiveMapController(
      deferLoad: true,
      now: tester.binding.clock.now,
    );
    expect(deferred.loaded.value, isFalse);
    deferred.seedStartCamera(lat: 11.556, lng: 104.928);
    deferred.allowLoad();
    expect(deferred.loaded.value, isTrue);
    expect(deferred.startCamera.target.latitude, closeTo(11.556, 1e-9));
    expect(deferred.startCamera.target.longitude, closeTo(104.928, 1e-9));
    expect(deferred.startCamera.zoom, 16.5);
    deferred.dispose();
  });

  testWidgets('every recorded fix is drawn as a dot without gaps or duplicates', (
    tester,
  ) async {
    await open(tester);
    await controller.setRouteFixes(const [
      (
        lat: 11.5500,
        lng: 104.9200,
        accuracyM: 6.0,
        speedMps: 0.0,
        timestampMs: 1000,
        motionState: 'STILL',
      ),
      (
        lat: 11.5510,
        lng: 104.9200,
        accuracyM: 8.0,
        speedMps: 10.0,
        timestampMs: 12000,
        motionState: 'IN_VEHICLE',
      ),
    ]);
    await tester.pump(const Duration(seconds: 1));
    controller.pushFix(
      lat: 11.5520,
      lng: 104.9200,
      accuracyM: 5.0,
      speedMps: 12.0,
      timestampMs: 22000,
      motionState: 'IN_VEHICLE',
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));

    final allDots = [...dots(map.route.last), ...dots(map.marker.last)];
    expect(allDots.map((d) => d.index), [0, 1, 2]);
    expect(allDots.map((d) => d.lat), [
      closeTo(11.5500, 1e-9),
      closeTo(11.5510, 1e-9),
      closeTo(11.5520, 1e-9),
    ]);
    controller.dispose();
  });

  testWidgets('tapping a recorded dot inspects its lat/lng and steps prev/next', (
    tester,
  ) async {
    await open(tester);
    await controller.setRouteFixes(const [
      (
        lat: 11.550000,
        lng: 104.920000,
        accuracyM: 7.0,
        speedMps: 0.0,
        timestampMs: 1_700_000_000_000,
        motionState: 'STILL',
      ),
      (
        lat: 11.551000,
        lng: 104.920000,
        accuracyM: 9.0,
        speedMps: 10.0,
        timestampMs: 1_700_000_011_000,
        motionState: 'IN_VEHICLE',
      ),
    ]);

    // Tap near fix #2 (within ~11 m at zoom 14).
    final hit = await controller.onMapTap(const LatLng(11.55105, 104.9200));
    expect(hit, isTrue);
    final fix = controller.selectedFix.value;
    expect(fix, isNotNull);
    expect(fix!.index, 1);
    expect(fix.total, 2);
    expect(fix.lat, closeTo(11.551, 1e-9));
    expect(fix.lng, closeTo(104.920, 1e-9));
    expect(fix.gapMetres, closeTo(111.32, 1.0));
    expect(fix.gapDuration, const Duration(seconds: 11));
    expect(hasSelectedFeature(map.marker.last), isTrue);

    // Step back to fix #1 and confirm camera pans.
    await controller.stepSelectedFix(-1);
    expect(controller.selectedFix.value?.index, 0);
    expect(controller.following.value, isFalse);

    // Tap far away clears selection.
    final miss = await controller.onMapTap(const LatLng(11.600, 104.990));
    expect(miss, isFalse);
    expect(controller.selectedFix.value, isNull);
    expect(hasSelectedFeature(map.marker.last), isFalse);
    controller.dispose();
  });

  testWidgets('FixInspectorCard renders exact lat/lng and handles copy', (
    tester,
  ) async {
    final selected = ValueNotifier<RecordedFix?>((
      index: 1,
      total: 5,
      lat: 11.556374,
      lng: 104.928209,
      accuracyM: 12.4,
      speedMps: 10.0,
      timestampMs: 1_700_000_011_000,
      motionState: 'IN_VEHICLE',
      gapMetres: 184.0,
      gapDuration: const Duration(seconds: 14),
    ));
    addTearDown(selected.dispose);
    String? copied;
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FixInspectorCard(
            selected: selected,
            onPrev: () {},
            onNext: () {},
            onClose: () => closed = true,
            onCopy: (c) => copied = c,
          ),
        ),
      ),
    );
    expect(find.text('#2/5'), findsOneWidget);
    expect(find.text('11.556374, 104.928209'), findsOneWidget);
    expect(find.text('±12m'), findsOneWidget);
    expect(find.text('36 km/h'), findsOneWidget);
    expect(find.text('+184m · 14s'), findsOneWidget);
    expect(find.text('IN_VEHICLE'), findsOneWidget);

    await tester.tap(find.text('11.556374, 104.928209'));
    expect(copied, '11.556374, 104.928209');
    await tester.tap(find.byTooltip('Close'));
    expect(closed, isTrue);
  });

  testWidgets('all map layers disable native interaction so onMapClick fires on dots', (
    tester,
  ) async {
    await open(tester);
    expect(map.layerInteractions, isNotEmpty);
    for (final entry in map.layerInteractions.entries) {
      expect(
        entry.value,
        isFalse,
        reason: 'layer ${entry.key} must not intercept onMapClick',
      );
    }
    controller.dispose();
  });

  testWidgets('showPosition does not resend committed route-src on parked fixes', (
    tester,
  ) async {
    await open(tester);
    await controller.setRoute(const [
      (lat: 11.550, lng: 104.920),
      (lat: 11.551, lng: 104.920),
    ]);
    map.route.clear();
    await controller.showPosition(lat: 11.5511, lng: 104.9201);
    expect(map.route, isEmpty);
    expect(map.marker, isNotEmpty);
    controller.dispose();
  });

  testWidgets('mergeRouteFixes keeps uploaded prefix and updates parked zone', (
    tester,
  ) async {
    await open(tester);
    await controller.setRouteFixes(const [
      (
        lat: 11.550,
        lng: 104.920,
        accuracyM: 5.0,
        speedMps: 5.0,
        timestampMs: 1000,
        motionState: 'IN_VEHICLE',
      ),
      (
        lat: 11.551,
        lng: 104.920,
        accuracyM: 5.0,
        speedMps: 5.0,
        timestampMs: 2000,
        motionState: 'IN_VEHICLE',
      ),
    ]);
    controller.onParked(ended: true);
    await tester.pump();
    // Simulate earlier point (ts=1000) uploaded & deleted, and a newer point (ts=3000) recorded while hidden.
    await controller.mergeRouteFixes(const [
      (
        lat: 11.551,
        lng: 104.920,
        accuracyM: 5.0,
        speedMps: 5.0,
        timestampMs: 2000,
        motionState: 'IN_VEHICLE',
      ),
      (
        lat: 11.560,
        lng: 104.930,
        accuracyM: 5.0,
        speedMps: 0.0,
        timestampMs: 3000,
        motionState: 'STILL',
      ),
    ]);
    expect(line(map.route.last), [11.550, 11.551, 11.560]);
    // Parked zone circle should now be centered around the new parked point (11.560), not 11.551.
    final ring =
        ((map.zone.last['features'] as List).single['geometry']
                as Map)['coordinates'][0]
            as List;
    final avgLat =
        ring.map((p) => (p as List)[1] as double).reduce((a, b) => a + b) /
        ring.length;
    expect(avgLat, closeTo(11.560, 0.001));
    controller.dispose();
  });

  testWidgets('onMapTap handles concurrent route clear without RangeError', (
    tester,
  ) async {
    await open(tester);
    await controller.setRoute(const [(lat: 11.550, lng: 104.920)]);
    map.onQueryCamera = () async {
      await controller.setRoute(const []);
      return const CameraPosition(target: LatLng(11.550, 104.920), zoom: 16);
    };
    final hit = await controller.onMapTap(const LatLng(11.550, 104.920));
    expect(hit, isFalse);
    expect(controller.selectedFix.value, isNull);
    controller.dispose();
  });
}
