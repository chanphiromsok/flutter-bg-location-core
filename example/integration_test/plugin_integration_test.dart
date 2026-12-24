// Runs on a device/emulator inside the real example app, so it can reach the native engine.
//   flutter test integration_test
import 'package:bg_location_core/bg_location_core.dart';
import 'package:bg_location_example/features/tracking/map/live_map_controller.dart';
import 'package:bg_location_example/features/tracking/map/live_map_layer.dart';
import 'package:bg_location_example/main.dart' as app;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the native engine answers and tracking is off by default', (
    tester,
  ) async {
    await BgEngine.configure();
    expect(await BgEngine.isEnabled(), isFalse);
    expect(await BgEngine.state(), EngineState.disabled);
    expect((await BgEngine.getConfig())['stationaryRadius'], isA<double>());
  });

  testWidgets('a null resets a setting and a wrong key changes nothing', (
    tester,
  ) async {
    final before = await BgEngine.getConfig();
    await BgEngine.setConfig({
      'stationaryRadius': 42,
      'headers': {'X-Test': '1'},
    });
    final changed = await BgEngine.getConfig();
    expect(changed['stationaryRadius'], 42.0);
    expect(changed['headers'], {'X-Test': '1'});
    await expectLater(
      BgEngine.setConfig({'stationaryRadius': 50, 'noSuchKey': 1}),
      throwsA(
        isA<PlatformException>().having(
          (e) => '${e.code} ${e.message}',
          'text',
          contains('noSuchKey'),
        ),
      ),
    );
    expect((await BgEngine.getConfig())['stationaryRadius'], 42.0);
    await BgEngine.setConfig({'stationaryRadius': null, 'headers': null});
    expect((await BgEngine.getConfig()).keys.toSet(), before.keys.toSet());
    expect((await BgEngine.getConfig())['stationaryRadius'], isNot(42.0));
  });

  testWidgets('the screen opens and draws the map without errors', (
    tester,
  ) async {
    app.main();
    // The map is a platform view and never "settles", so wait a fixed time instead of pumpAndSettle.
    await tester.pump(const Duration(seconds: 6));
    expect(find.text("LET'S ROLL"), findsOneWidget);
    expect(find.text('🛑 OFF'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the real map takes every layer and shows a position', (
    tester,
  ) async {
    final map = LiveMapController();
    Object? error;
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMapLayer(controller: map, onError: (e) => error = e),
      ),
    );
    for (var i = 0; i < 40 && !map.isReady && error == null; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(error, isNull);
    expect(map.isReady, isTrue);

    map
      ..pushFix(lat: 51.5, lng: -0.12)
      ..onMoving();
    await tester.pump(const Duration(seconds: 3));
    final camera = await map.camera;
    expect(camera!.target.latitude, closeTo(51.5, 0.001));
    expect(camera.target.longitude, closeTo(-0.12, 0.001));
    expect(camera.zoom, closeTo(16.5, 0.1));
    expect(camera.tilt, 0);
  });
}
