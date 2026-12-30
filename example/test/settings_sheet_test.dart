import 'package:bg_location_example/features/settings/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  var opened = 0;
  var oemOpened = 0;
  Future<void> open(
    WidgetTester tester, {
    required Future<void> Function(Map<String, Object?>) onSave,
    bool isAndroid = false,
    int? storedCount,
    Future<void> Function()? onResetDefaults,
    Future<void> Function()? onUploadNow,
    Future<void> Function()? onClearLocations,
    OemBatteryGuide? oemBattery,
  }) async {
    // A small phone: an overflow fails the test.
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSettingsSheet(
              context,
              SettingsSheet(
                config: const {
                  'desiredAccuracy': 'high',
                  'locationUpdateIntervalMs': 5000,
                  'distanceFilter': 10.0,
                  'stationaryRadius': 30.0,
                  'stopTimeoutMs': 180000,
                  'maxAccuracy': 50.0,
                  'enableActivityRecognition': true,
                  'enableSignificantMotion': true,
                  'directGps': false,
                  'keepAwakeOnWifi': true,
                  'preferGpsOverNetwork': true,
                  'preventSuspend': true,
                  'disableStopDetection': false,
                  'stopOnTerminate': false,
                  'url': 'https://example.com',
                  'debug': true,
                },
                isAndroid: isAndroid,
                storedCount: storedCount,
                onResetDefaults: onResetDefaults,
                onUploadNow: onUploadNow,
                onClearLocations: onClearLocations,
                onSave: onSave,
                onShareReport: () async {},
                permissions: () async => const [
                  (name: 'Location', value: 'Only while using', enough: false),
                ],
                onOpenPhoneSettings: () async => opened++,
                oemBattery: oemBattery,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('only what changed is saved, and the sheet closes', (
    tester,
  ) async {
    Map<String, Object?>? saved;
    await open(tester, onSave: (changes) async => saved = {...changes});
    expect(find.text('NO CHANGES'), findsOneWidget);

    await tester.tap(find.text('10 s'));
    await tester.tap(find.text('Low'));
    await tester.tap(find.text('High')); // back again: not a change
    await tester.pump();
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();
    expect(saved, {'locationUpdateIntervalMs': 10000});
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('an emptied address is saved as empty', (tester) async {
    Map<String, Object?>? saved;
    await open(tester, onSave: (changes) async => saved = {...changes});
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();
    expect(saved, {'url': ''});
  });

  testWidgets('it shows what is allowed and opens the phone settings', (
    tester,
  ) async {
    await open(tester, onSave: (_) async {});
    await tester.ensureVisible(find.text('APP SETTINGS'));
    await tester.pump();
    expect(find.text('Only while using'), findsOneWidget);
    opened = 0;
    await tester.tap(find.text('APP SETTINGS'));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('a refused setting is shown and keeps the sheet open', (
    tester,
  ) async {
    await open(tester, onSave: (_) async => throw 'not allowed');
    await tester.tap(find.text('1 s'));
    await tester.pump();
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();
    expect(find.text('not allowed'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('shows Android OEM battery guidance and opens autostart settings', (
    tester,
  ) async {
    oemOpened = 0;
    await open(
      tester,
      onSave: (_) async {},
      oemBattery: (
        instructions: 'Enable Autostart and lock the app in Recents',
        onOpen: () async => oemOpened++,
      ),
    );
    await tester.ensureVisible(find.text('BATTERY'));
    await tester.pump();
    expect(
      find.text('Enable Autostart and lock the app in Recents'),
      findsOneWidget,
    );
    await tester.tap(find.text('BATTERY'));
    await tester.pump();
    expect(oemOpened, 1);
  });

  testWidgets('saves Pathlight-style radius, maxAccuracy, and behavior toggles', (
    tester,
  ) async {
    Map<String, Object?>? saved;
    await open(
      tester,
      isAndroid: true,
      onSave: (changes) async => saved = {...changes},
    );

    await tester.ensureVisible(find.text('200 m'));
    await tester.tap(find.text('200 m'));
    await tester.ensureVisible(find.text('150 m').last);
    await tester.tap(find.text('150 m').last);
    await tester.ensureVisible(find.text('Prevent suspend'));
    await tester.tap(find.text('Prevent suspend'));
    await tester.ensureVisible(find.text('Disable stop detection'));
    await tester.tap(find.text('Disable stop detection'));
    await tester.ensureVisible(find.text('Stop on terminate'));
    await tester.tap(find.text('Stop on terminate'));
    await tester.ensureVisible(find.text('Direct GPS (high-accuracy trips)'));
    await tester.tap(find.text('Direct GPS (high-accuracy trips)'));
    await tester.ensureVisible(find.text('Keep awake on Wi-Fi'));
    await tester.tap(find.text('Keep awake on Wi-Fi'));
    await tester.ensureVisible(find.text('Trust GPS over Wi-Fi location'));
    await tester.tap(find.text('Trust GPS over Wi-Fi location'));
    await tester.pump();

    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();
    expect(saved, {
      'stationaryRadius': 200.0,
      'maxAccuracy': 150.0,
      'preventSuspend': false,
      'disableStopDetection': true,
      'stopOnTerminate': true,
      'directGps': true,
      'keepAwakeOnWifi': false,
      'preferGpsOverNetwork': false,
    });
  });

  testWidgets('hides Android-only toggles on iOS', (tester) async {
    await open(tester, isAndroid: false, onSave: (_) async {});
    expect(find.text('Significant motion (sns_smd)'), findsNothing);
    expect(find.text('Direct GPS (high-accuracy trips)'), findsNothing);
    expect(find.text('Keep awake on Wi-Fi'), findsNothing);
    expect(find.text('Trust GPS over Wi-Fi location'), findsNothing);
  });

  testWidgets('reset, upload now, and confirmed clear locations work', (
    tester,
  ) async {
    var resets = 0;
    var uploads = 0;
    var clears = 0;
    await open(
      tester,
      storedCount: 42,
      onResetDefaults: () async => resets++,
      onUploadNow: () async => uploads++,
      onClearLocations: () async => clears++,
      onSave: (_) async {},
    );

    await tester.ensureVisible(find.text('UPLOAD NOW'));
    await tester.pump();
    expect(find.text('42 pts'), findsOneWidget);
    await tester.tap(find.text('UPLOAD NOW'));
    await tester.pump();
    expect(uploads, 1);

    // Cancel leaves locations untouched and keeps the sheet open.
    await tester.ensureVisible(find.text('CLEAR DATA'));
    await tester.tap(find.text('CLEAR DATA'));
    await tester.pumpAndSettle();
    expect(find.text('Clear trail?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(clears, 0);
    expect(find.text('Settings'), findsOneWidget);

    // Confirm clears locations and closes the sheet.
    await tester.tap(find.text('CLEAR DATA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(clears, 1);
    expect(find.text('Settings'), findsNothing);

    // Re-open and test Reset button in header.
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(resets, 1);
    expect(find.text('Settings'), findsNothing);
  });
}
