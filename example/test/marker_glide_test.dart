import 'package:bg_location_example/features/tracking/map/marker_glide.dart';
import 'package:flutter_test/flutter_test.dart';

/// [metres] north and east of 0, 0.
GeoPoint _at(double north, [double east = 0]) =>
    (lat: north / 111320, lng: east / 111320);

void main() {
  final start = DateTime(2026);
  DateTime after(int ms) => start.add(Duration(milliseconds: ms));

  late MarkerGlide glide;
  setUp(() {
    glide = MarkerGlide()
      ..add(_at(0), start, animate: true)
      ..add(_at(50), after(5000), animate: true);
  });

  double north() => glide.position!.lat * 111320;

  test('it moves at a steady pace for as long as the phone took', () {
    expect(north(), 0); // not a jump
    for (var ms = 6000; ms <= 9000; ms += 1000) {
      expect(glide.step(after(ms)), isFalse);
      expect(north(), closeTo((ms - 5000) / 100, 0.01));
      expect(glide.reached, 1); // the line ends at the marker, not ahead of it
    }
    expect(glide.step(after(10000)), isTrue);
    expect(north(), closeTo(50, 0.01));
    expect(glide.isMoving, isFalse);
  });

  test('a point that comes early does not cut the corner', () {
    glide
      ..step(after(7500)) // half way
      ..add(_at(50, 25), after(7500), animate: true);
    final seen = <(double, double)>[];
    for (var ms = 7600; ms <= 10000; ms += 100) {
      glide.step(after(ms));
      seen.add((north(), glide.position!.lng * 111320));
    }
    // It first finishes the way north, then goes east.
    expect(seen.every((p) => p.$2 < 0.01 || (p.$1 - 50).abs() < 0.01), isTrue);
    expect(seen.last.$2, closeTo(25, 0.01));
    expect(glide.reached, 3);
  });

  test('it turns over the shorter side', () {
    glide.bearing = 350;
    glide.step(after(5100)); // the way is north, 0 degrees
    expect(glide.bearing, closeTo(352.5, 0.01));
  });

  test('a gap in the trip and a hidden app jump at once', () {
    glide.add(_at(5000), after(9000), animate: true);
    expect(north(), closeTo(5000, 0.01));
    glide.add(_at(5010), after(14000), animate: false);
    expect(glide.isMoving, isFalse);
    expect(glide.reached, 4);
  });

  test('directions and distances', () {
    expect(directionBetween(_at(0), _at(0, 100)), closeTo(90, 0.01));
    expect(directionBetween(_at(0), _at(0, -100)), closeTo(270, 0.01));
    expect(directionBetween(_at(0), _at(0, 0.5)), isNull);
    // At 60 degrees north a degree east is half as long as one north.
    const north60 = (lat: 60.0, lng: 0.0);
    expect(
      directionBetween(north60, (lat: 60.001, lng: 0.002)),
      closeTo(45, 0.1),
    );
    for (final p in circleAround(north60, 100)) {
      expect(metresBetween(north60, p), closeTo(100, 0.1));
    }
  });
}
