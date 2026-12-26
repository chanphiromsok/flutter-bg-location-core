import 'package:bg_location_example/features/tracking/widgets/permission_intro.dart';
import 'package:bg_location_example/features/tracking/widgets/system_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('it asks once and gives back the answer', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568); // an overflow fails the test
    addTearDown(tester.view.reset);
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                answer = await explainPermissions(context, motion: true),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Location: Always'), findsOneWidget);
    expect(find.text('Motion and activity'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(2, 2)); // beside it: not a yes
    await tester.pumpAndSettle();
    expect(answer, isFalse);
  });

  testWidgets('it waits for a question that comes up late', (tester) async {
    void state(AppLifecycleState s) =>
        tester.binding.handleAppLifecycleStateChanged(s);
    state(AppLifecycleState.resumed);
    var closed = false;
    systemDialogClosed().then((_) => closed = true);

    await tester.pump(const Duration(milliseconds: 600));
    state(AppLifecycleState.inactive); // the question appears
    await tester.pump(const Duration(seconds: 20)); // and is read slowly
    expect(closed, isFalse);
    state(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 100));
    expect(closed, isTrue);
  });

  testWidgets('it does not wait for a question that never comes', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var closed = false;
    systemDialogClosed().then((_) => closed = true);
    await tester.pump(const Duration(milliseconds: 1400));
    expect(closed, isFalse);
    await tester.pump(const Duration(milliseconds: 200));
    expect(closed, isTrue);
  });

  testWidgets('OEM battery prompt shows phone guidance and returns choice', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568); // an overflow fails the test
    addTearDown(tester.view.reset);
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await offerOemBatterySettings(
              context,
              instructions:
                  'App Info → Battery usage → enable Allow background activity and Allow auto-launch, and lock the app in Recents',
              restricted: true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Background battery is restricted'), findsOneWidget);
    expect(find.textContaining('lock the app in Recents'), findsOneWidget);
    await tester.tap(find.text('Open phone settings'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ride without'));
    await tester.pumpAndSettle();
    expect(answer, isFalse);
  });
}
