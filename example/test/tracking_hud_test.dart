import 'package:bg_location_core/bg_location_core.dart';
import 'package:bg_location_example/features/tracking/screens/live_tracking_screen.dart';
import 'package:bg_location_example/features/tracking/state/tracking_hud_controller.dart';
import 'package:bg_location_example/features/tracking/widgets/map_buttons.dart';
import 'package:bg_location_example/features/tracking/widgets/sticker_primitives.dart';
import 'package:bg_location_example/features/tracking/widgets/tracking_hud_overlay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

LocationRecord _record(double latitude, double odometer) => LocationRecord(
  latitude: latitude,
  longitude: 0,
  accuracy: 5,
  speed: 0,
  bearing: -1,
  altitude: 0,
  timestamp: 0,
  isMock: false,
  batteryLevel: 1,
  batteryCharging: false,
  motionState: 'UNKNOWN',
  odometer: odometer,
);

void main() {
  late TrackingHudController hud;
  final following = ValueNotifier(true);
  setUp(() => hud = TrackingHudController());
  tearDown(() => hud.dispose());

  Future<void> show(WidgetTester tester, {required double width}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              TopHudBar(hud: hud, onToggleLowPower: () {}),
              BottomTelemetryDock(
                hud: hud,
                buttons: MapButtons(
                  following: following,
                  onLocate: () {},
                  onSettings: () {},
                ),
                onToggleTracking: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('a fix changes only the texts that show it', (tester) async {
    await show(tester, width: 400);
    expect(find.text('🛑 OFF'), findsOneWidget);
    expect(find.text("LET'S ROLL"), findsOneWidget);
    final button = tester.widget(find.byType(TactileButton));

    hud
      ..onFix(speedMps: 10, accuracyMeters: 4.6, odometerMeters: 1234)
      ..storedPoints.value = 7;
    await tester.pump();
    expect(find.text('36'), findsOneWidget);
    expect(find.text('🎯 ±5m'), findsOneWidget);
    expect(find.text('🛣️ 1.2 km'), findsOneWidget);
    expect(find.text('📍 7 PTS'), findsOneWidget);
    expect(tester.widget(find.byType(TactileButton)), same(button));

    // Less than 0.1 km further and the same speed: nothing to rebuild.
    hud.onFix(speedMps: 10, accuracyMeters: 4.6, odometerMeters: 1240);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a known activity names the trip', (tester) async {
    await show(tester, width: 400);
    hud.setPhase(TrackingPhase.moving);
    await tester.pump();
    expect(find.text('🔥 ROLLING'), findsOneWidget);
    hud.activity.value = 'ON_FOOT';
    await tester.pump();
    expect(find.text('🚶 WALKING'), findsOneWidget);
    hud.setPhase(TrackingPhase.stationary);
    await tester.pump();
    expect(find.text('💤 PARKED'), findsOneWidget);
  });

  testWidgets('the longest labels fit on a narrow phone', (tester) async {
    hud
      ..setPhase(TrackingPhase.stationary)
      ..power.value = (low: true, seconds: 30)
      ..uploads.value = true
      ..storedPoints.value = 10000
      ..onFix(speedMps: 90, accuracyMeters: 9999, odometerMeters: 1234567);
    await show(tester, width: 320); // an overflow fails the test
    expect(find.text('☁️ 10000 QUEUED'), findsOneWidget);
    expect(find.text('STOP RIDE'), findsOneWidget);
  });

  test('an unknown speed shows as 0, and so does a parked phone', () {
    hud.onFix(speedMps: -1, accuracyMeters: 5, odometerMeters: 0);
    expect(hud.speedKmh.value, 0);
    hud
      ..onFix(speedMps: 10, accuracyMeters: 5, odometerMeters: 0)
      ..setPhase(TrackingPhase.stationary);
    expect(hud.speedKmh.value, 0);
  });

  test('only the latest trip is drawn, oldest point first', () {
    final stored = [_record(4, 30), _record(3, 10), _record(2, 0)];
    final older = [_record(1, 900), _record(0, 800)];
    expect(currentTrip([...stored, ...older]).map((r) => r.latitude), [
      2,
      3,
      4,
    ]);
    expect(currentTrip([]), isEmpty);
  });

  // Seen on a OnePlus: the phone killed the app, and the engine's distance came back 31 m lower.
  test('a small step back in the distance does not hide the ride', () {
    final stored = [_record(4, 12914), _record(3, 12945), _record(2, 6000)];
    expect(currentTrip([...stored, _record(1, 0)]), hasLength(4));
  });

  test('a new trip that begins with a few metres is told from the old one', () {
    final trips = [_record(3, 80), _record(2, 12), _record(1, 900)];
    expect(currentTrip(trips).map((r) => r.latitude), [2, 3]);
  });

  test('a new trip whose first points are gone is not joined to the old one', () {
    expect(currentTrip([_record(2, 5000), _record(1, 8000)]), hasLength(1));
  });

  test('a new trip after a short one is still a new trip', () {
    expect(currentTrip([_record(3, 0), _record(2, 40), _record(1, 0)]), [
      isA<LocationRecord>().having((r) => r.latitude, 'latitude', 3),
    ]);
  });

  testWidgets('map clear button invokes onClear when provided', (tester) async {
    var cleared = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapButtons(
            following: following,
            onClear: () => cleared++,
            onLocate: () {},
            onSettings: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Clear trail'));
    expect(cleared, 1);
  });
}
