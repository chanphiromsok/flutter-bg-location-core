// Runs on a device/emulator inside the real example app, so it can reach the native engine.
//   flutter test integration_test
import 'package:bg_location_core/bg_location_core.dart';
import 'package:bg_location_example/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the native engine answers and tracking is off by default', (
    tester,
  ) async {
    final bg = BgLocation.instance;
    await bg.configure();
    expect(await bg.isEnabled(), isFalse);
    expect(await bg.state(), EngineState.disabled);
    expect((await bg.getConfig())['stationaryRadius'], isA<double>());
  });

  testWidgets('the Map tab opens and draws without errors', (tester) async {
    app.main();
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('Map'));
    // The map is a platform view and never "settles", so wait a fixed time instead of pumpAndSettle.
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Tracking'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
