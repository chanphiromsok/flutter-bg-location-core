import 'package:bg_location_example/features/tracking/map/route_frame.dart';
import 'package:bg_location_example/features/tracking/widgets/one_shot_effects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the shockwave plays once and then draws nothing', (
    tester,
  ) async {
    final trigger = EffectTrigger();
    addTearDown(trigger.dispose);
    await tester.pumpWidget(MaterialApp(home: Shockwave(trigger: trigger)));
    final ring = find.descendant(
      of: find.byType(Shockwave),
      matching: find.byType(CustomPaint),
    );
    expect(tester.hasRunningAnimations, isFalse);
    expect(ring, paintsNothing);

    trigger.fire();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(ring, paints..circle());

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(ring, paintsNothing);
  });

  testWidgets('the badge pops once, and only when the last point is uploaded', (
    tester,
  ) async {
    final waiting = ValueNotifier(3);
    final uploads = ValueNotifier(true);
    addTearDown(waiting.dispose);
    addTearDown(uploads.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PopWhenSynced(
          waiting: waiting,
          uploads: uploads,
          child: const SizedBox(),
        ),
      ),
    );
    Future<bool> popsAt(int value) async {
      waiting.value = value;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final pops = tester.hasRunningAnimations;
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse); // it always ends
      return pops;
    }

    expect(await popsAt(0), isTrue); // also as the very first change
    expect(await popsAt(2), isFalse);
    expect(await popsAt(0), isTrue);
    expect(await popsAt(1), isFalse);
    uploads.value = false;
    expect(await popsAt(0), isFalse); // nothing was uploaded anywhere
  });

  test('the whole route fits between the HUD parts', () {
    const size = Size(400, 800);
    const padding = EdgeInsets.fromLTRB(40, 100, 40, 300);
    // At the equator 0.01 degrees are 1/36000 of the world.
    final frame = frameRoute(
      const [(lat: 0, lng: 0), (lat: 0, lng: 0.01)],
      size: size,
      padding: padding,
      maxZoom: 22,
    );
    // 320 free pixels for it: 320 * 36000 / 512 = 22500 = 2 to the 14.46.
    expect(frame.zoom, closeTo(14.46, 0.01));
    expect(frame.target.lng, closeTo(0.005, 1e-9));
    // The free part is 100 pixels above the middle, so the camera looks south of the route.
    expect(frame.target.lat, closeTo(-100 * 0.01 / 320, 1e-6));

    final point = frameRoute(
      const [(lat: 51.5, lng: -0.12)],
      size: size,
      padding: EdgeInsets.zero,
    );
    expect(point.zoom, 16.5); // not closer than that
    expect(point.target.lat, closeTo(51.5, 1e-9));
  });
}
