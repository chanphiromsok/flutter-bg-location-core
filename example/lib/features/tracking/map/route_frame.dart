import 'dart:math';

import 'package:flutter/painting.dart';

import 'marker_glide.dart';

/// The camera that shows all of [points] from above, inside [padding] of a map of [size].
({GeoPoint target, double zoom}) frameRoute(
  Iterable<GeoPoint> points, {
  required Size size,
  required EdgeInsets padding,
  double maxZoom = 16.5,
}) {
  // The map's own flat world, 1 wide and 1 high.
  final xs = points.map((p) => (p.lng + 180) / 360);
  final ys = points.map((p) {
    final s = sin(p.lat * pi / 180);
    return 0.5 - log((1 + s) / (1 - s)) / (4 * pi);
  });
  final left = xs.reduce(min), right = xs.reduce(max);
  final top = ys.reduce(min), bottom = ys.reduce(max);

  final free = padding.deflateSize(size);
  final scale = min(
    max(free.width, 50) / max(right - left, 1e-9),
    max(free.height, 50) / max(bottom - top, 1e-9),
  );
  // At zoom 0 the world is one tile of 512 pixels.
  final zoom = min(log(scale / 512) / ln2, maxZoom);
  final pixels = 512 * pow(2, zoom);

  // The camera looks at the middle of the screen, the route belongs in the middle of the free part.
  final x = (left + right) / 2 + (padding.right - padding.left) / 2 / pixels;
  final y = (top + bottom) / 2 + (padding.bottom - padding.top) / 2 / pixels;
  final n = pi * (1 - 2 * y);
  return (
    target: (lat: atan((exp(n) - exp(-n)) / 2) * 180 / pi, lng: x * 360 - 180),
    zoom: zoom,
  );
}
