import 'package:bg_location_example/features/settings/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  var opened = 0;
  Future<void> open(
    WidgetTester tester, {
    required Future<void> Function(Map<String, Object?>) onSave,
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
                  'stopTimeoutMs': 180000,
                  'url': 'https://example.com',
                  'debug': true,
                },
                onSave: onSave,
                onShareReport: () async {},
                permissions: () async => const [
                  (name: 'Location', value: 'Only while using', enough: false),
                ],
                onOpenPhoneSettings: () async => opened++,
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
    await tester.ensureVisible(find.text('OPEN PHONE SETTINGS'));
    await tester.pump();
    expect(find.text('Only while using'), findsOneWidget);
    opened = 0;
    await tester.tap(find.text('OPEN PHONE SETTINGS'));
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
}
