import 'dart:ui';

import 'package:bg_location_example/features/tracking/map/live_map_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Records what the controller asks the map to do.
class _FakeMap implements MapLibreMapController {
  final marker = <Object?>[];
  final camera = <List<dynamic>>[];

  @override
  Future<void> setGeoJsonSource(String id, Map<String, dynamic> json) async {
    if (id == 'pos-src') marker.add(json);
  }

  @override
  Future<bool?> moveCamera(CameraUpdate update) async {
    camera.add(update.toJson() as List<dynamic>);
    return true;
  }

  @override
  Future<bool?> animateCamera(CameraUpdate update, {Duration? duration}) =>
      moveCamera(update);

  /// Sources, layers and the image.
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
  late _FakeMap map;
  late LiveMapController controller;

  Future<void> open(WidgetTester tester) async {
    map = _FakeMap();
    controller = LiveMapController()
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
}
