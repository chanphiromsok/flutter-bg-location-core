import 'dart:math';

/// A place on the map, in degrees.
typedef GeoPoint = ({double lat, double lng});

/// Moves the marker along the route instead of letting it jump from fix to fix.
///
/// It travels to a new point in the time the phone needed to get there, so it keeps a steady pace and is about one point behind.
/// It holds no timer and no map: the caller passes the time in, which also makes it easy to test.
final class MarkerGlide {
  static const _slowest = Duration(seconds: 6);
  static const _fastest = Duration(milliseconds: 400);

  /// A gap in the trip: jump, so the marker never flies across the map.
  static const _jumpMetres = 500.0;

  final route = <GeoPoint>[];

  /// How many points of [route] the marker has reached. The line is drawn up to there.
  int reached = 0;
  GeoPoint? position;

  /// Direction of travel in degrees, or null while it is unknown.
  double? bearing;

  DateTime? _lastFix;
  DateTime? _lastStep;
  DateTime? _arrival;

  bool get isMoving => reached < route.length;

  void clear() {
    route.clear();
    reached = 0;
    bearing = null;
    _lastFix = null;
  }

  /// Adds the next point of the route. The marker starts to move with [step], or is there at once without [animate].
  void add(GeoPoint point, DateTime now, {required bool animate}) {
    final before = _lastFix;
    _lastFix = now;
    final from = route.lastOrNull;
    route.add(point);
    if (!animate ||
        before == null ||
        from == null ||
        metresBetween(from, point) > _jumpMetres) {
      return finish();
    }
    final gap = now.difference(before);
    _arrival = now.add(
      gap < _fastest
          ? _fastest
          : gap > _slowest
          ? _slowest
          : gap,
    );
    _lastStep = now;
  }

  /// Puts the marker on the last point.
  void finish() {
    reached = route.length;
    if (route.isEmpty) return;
    position = route.last;
    if (route.length > 1) {
      bearing =
          directionBetween(route[route.length - 2], route.last) ?? bearing;
    }
  }

  /// Moves the marker to where it should be at [now]. True when it passed a point, so the line has grown.
  bool step(DateTime now) {
    final arrival = _arrival;
    final last = _lastStep;
    if (!isMoving || arrival == null || last == null || position == null) {
      return false;
    }
    final left = arrival.difference(last).inMicroseconds;
    final elapsed = now.difference(last).inMicroseconds;
    _lastStep = now;
    if (elapsed >= left) {
      finish();
      return true;
    }

    var ahead = 0.0;
    var at = position!;
    for (final point in route.skip(reached)) {
      ahead += metresBetween(at, point);
      at = point;
    }
    var metres = ahead * elapsed / left;
    var passed = false;
    while (isMoving) {
      final next = route[reached];
      final distance = metresBetween(position!, next);
      _turnTowards(directionBetween(position!, next));
      if (distance > metres) {
        final part = metres / distance;
        position = (
          lat: position!.lat + (next.lat - position!.lat) * part,
          lng: position!.lng + (next.lng - position!.lng) * part,
        );
        break;
      }
      metres -= distance;
      position = next;
      reached++;
      passed = true;
    }
    return passed;
  }

  /// A quarter of the way each step, over the shorter side: a turn looks like a turn.
  void _turnTowards(double? target) {
    if (target == null) return;
    final now = bearing;
    if (now == null) {
      bearing = target;
      return;
    }
    final turn = (target - now + 540) % 360 - 180;
    bearing = (now + turn / 4 + 360) % 360;
  }
}

const _metresPerDegree = 111320.0;

({double north, double east}) _offset(GeoPoint from, GeoPoint to) => (
  north: (to.lat - from.lat) * _metresPerDegree,
  east: (to.lng - from.lng) * _metresPerDegree * cos(from.lat * pi / 180),
);

/// Good for the short distances between two points of a route.
double metresBetween(GeoPoint from, GeoPoint to) {
  final (:north, :east) = _offset(from, to);
  return sqrt(north * north + east * east);
}

/// Degrees clockwise from north, or null when the points are too close to tell.
double? directionBetween(GeoPoint from, GeoPoint to) {
  if (metresBetween(from, to) < 1) return null;
  final (:north, :east) = _offset(from, to);
  return (atan2(east, north) * 180 / pi + 360) % 360;
}

/// A closed ring of [metres] around [centre].
List<GeoPoint> circleAround(GeoPoint centre, double metres) => [
  for (var i = 0; i <= 48; i++)
    (
      lat: centre.lat + metres * cos(i * pi / 24) / _metresPerDegree,
      lng:
          centre.lng +
          metres *
              sin(i * pi / 24) /
              (_metresPerDegree * cos(centre.lat * pi / 180)),
    ),
];
