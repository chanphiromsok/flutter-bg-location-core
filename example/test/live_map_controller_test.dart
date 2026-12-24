import 'dart:ui';

import 'package:bg_location_example/features/tracking/map/live_map_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Records what the controller asks the map to do.
class _FakeMap implements MapLibreMapController {
  final marker = <Map<String, dynamic>>[];
  final route = <Map<String, dynamic>>[];
  final camera = <List<dynamic>>[];

  @override
  Future<void> setGeoJsonSource(String id, Map<String, dynamic> json) async {
    if (id == 'pos-src') marker.add(json);
    if (id == 'route-src') route.add(json);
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
      const CameraPosition(target: LatLng(51.7, -0.3), zoom: 14);

  /// Sources, layers and the image.
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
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

  testWidgets('the map is unloaded in the background and comes back', (
    tester,
  ) async {
    await open(tester);
    controller.visible = false;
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
}
