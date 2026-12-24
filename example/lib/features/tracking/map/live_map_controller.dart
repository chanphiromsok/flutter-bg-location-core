import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'marker_glide.dart';
import 'position_arrow.dart';
import 'route_frame.dart';

/// The light Positron style of OpenFreeMap, which needs no key, with fonts for Khmer names.
///
/// Khmer letters change their shape and place with their neighbours. The ready-made letters of a map style cannot do that, so the
/// style names a real font for them (`font-faces`). Latin names keep the style's own letters.
const kMapStyle = 'assets/map/positron_khmer.json';

/// The two ways the camera looks at a trip, both straight from above.
enum _Shot { position, wholeRoute }

/// Owns every update of the map. Nothing here rebuilds a widget, except the button that listens to [following].
///
/// Points are kept in [MarkerGlide] first and drawn when the style is ready and the app is on screen, so a fix that arrives while
/// the map loads or in the background is never lost, and costs no drawing.
final class LiveMapController {
  static const _followZoom = 16.5;
  static const _shotDuration = Duration(milliseconds: 700);

  /// From the whole world down to the first position.
  static const _firstFlight = Duration(milliseconds: 1600);

  /// Kept free for the HUD when the whole route is shown.
  static const _hudSpace = EdgeInsets.fromLTRB(48, 150, 48, 360);
  static const _frame = Duration(milliseconds: 40);

  /// The smallest exit fence the systems accept, which is what the engine places around a parked phone.
  static const _parkedZoneMetres = 100.0;

  /// Whether the camera stays on the position. Ends when the user moves the map, until [recenter].
  final following = ValueNotifier(true);

  final _glide = MarkerGlide();
  MapLibreMapController? _map;
  bool _styleReady = false;
  bool _zoomedIn = false;
  bool _visible = true;
  bool _drawing = false;
  Timer? _timer;

  /// The size of the map, from its widget.
  Size viewport = Size.zero;

  /// Parked: a dot instead of the arrow, inside its zone.
  bool _parked = false;
  GeoPoint? _parkedAt;

  /// The camera change that belongs to the current phase. It plays once, as soon as there is a map, a position and a screen.
  _Shot _shot = _Shot.position;
  bool _shotDue = false;
  DateTime? _shotEnds;

  /// This controller ended [following] to show the route, not the user.
  bool _showsRoute = false;

  /// Whether the map took all layers, so that positions show up.
  bool get isReady => _styleReady;

  @visibleForTesting
  Future<CameraPosition?> get camera async => _map?.queryCameraPosition();

  void attach(MapLibreMapController controller) => _map = controller;

  void dispose() {
    _timer?.cancel();
    _map = null;
    _styleReady = false;
    following.dispose();
  }

  /// Off screen nothing is animated or drawn: the engine keeps recording for hours there.
  set visible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    _timer?.cancel();
    _timer = null; // or the next fix would not start it again
    _glide.finish();
    if (visible) unawaited(_drawAll());
  }

  void onUserMove() {
    following.value = false;
    _showsRoute = false;
    _shotDue = false;
  }

  /// A trip runs: one flight down to the marker.
  void onMoving() {
    _leavePark();
    // Whoever looks around the map by hand keeps their view.
    if (_showsRoute) following.value = true;
    _showsRoute = false;
    if (following.value) _take(_Shot.position);
  }

  /// Parked: draws the zone the engine watches, and shows the trip from above when it [ended] just now.
  void onParked({required bool ended}) {
    _glide.finish();
    _parked = true;
    _parkedAt = _glide.position;
    if (ended && following.value) _showRoute();
    unawaited(_drawAll());
  }

  /// Tracking was switched off: the trip from above.
  void onStopped() {
    _leavePark();
    _showRoute();
    unawaited(_drawAll());
  }

  void _leavePark() {
    if (!_parked) return;
    _parked = false;
    _parkedAt = null;
    unawaited(_drawAll());
  }

  void _showRoute() {
    _glide.finish();
    following.value = false;
    _showsRoute = true;
    _take(_Shot.wholeRoute);
  }

  void _take(_Shot shot) {
    _shot = shot;
    _shotDue = true;
    unawaited(_playShot());
  }

  /// Back to the current position. False when there is none yet.
  Future<bool> recenter() async {
    following.value = true;
    _showsRoute = false;
    if (_glide.position == null) return false;
    _take(_Shot.position);
    return true;
  }

  Future<void> onStyleLoaded() async {
    final map = _map;
    if (map == null) return;

    await map.addGeoJsonSource('zone-src', _zoneGeoJson());
    await map.addFillLayer(
      'zone-src',
      'zone-fill',
      const FillLayerProperties(fillColor: '#2D6BFF', fillOpacity: 0.12),
    );
    await map.addLineLayer(
      'zone-src',
      'zone-edge',
      const LineLayerProperties(
        lineColor: '#2D6BFF',
        lineWidth: 2.5,
        lineDasharray: [2, 1.5],
      ),
    );

    // The route and the marker are two sources, so that a frame of the marker never sends the whole route again. The marker's
    // source also has the piece of line it is drawing right now.
    const line = LineLayerProperties(
      lineColor: '#2D6BFF',
      lineWidth: 6.0,
      lineCap: 'round',
      lineJoin: 'round',
    );
    await map.addGeoJsonSource('route-src', _routeGeoJson());
    await map.addLineLayer('route-src', 'route-line', line);
    await map.addGeoJsonSource('pos-src', _markerGeoJson());
    await map.addLineLayer(
      'pos-src',
      'pos-line',
      line,
      filter: _kindIs('line'),
    );
    await map.addCircleLayer(
      'pos-src',
      'pos-halo',
      const CircleLayerProperties(
        circleRadius: 26.0,
        circleColor: '#2D6BFF',
        circleOpacity: 0.18,
      ),
      filter: ['!', _kindIs('line')],
    );
    await map.addCircleLayer(
      'pos-src',
      'pos-dot',
      const CircleLayerProperties(
        circleRadius: 8.5,
        circleColor: '#2D6BFF',
        circleStrokeWidth: 3.0,
        circleStrokeColor: '#FFFFFF',
      ),
      filter: _kindIs('dot'),
    );
    await map.addImage('pos-arrow', await drawPositionArrow());
    await map.addSymbolLayer(
      'pos-src',
      'pos-arrow',
      const SymbolLayerProperties(
        iconImage: 'pos-arrow',
        iconRotate: ['get', 'bearing'],
        // Turns with the map, so it keeps pointing along the road.
        iconRotationAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      filter: _kindIs('arrow'),
    );
    _styleReady = true;
    await _drawAll(); // whatever arrived meanwhile
  }

  /// Adds a fix of a trip. The marker glides to it.
  void pushFix({required double lat, required double lng}) {
    final animate = _visible && _styleReady;
    _glide.add((lat: lat, lng: lng), DateTime.now(), animate: animate);
    if (!animate) return;
    if (_glide.isMoving) {
      _timer ??= Timer.periodic(_frame, (_) => _onFrame());
    } else {
      unawaited(_drawAll());
    }
  }

  /// Shows a position that is not part of the route.
  Future<void> showPosition({required double lat, required double lng}) {
    _glide
      ..finish()
      ..position = (lat: lat, lng: lng);
    if (_parked) _parkedAt ??= _glide.position;
    return _drawAll();
  }

  /// Replaces the route, oldest point first.
  Future<void> setRoute(Iterable<GeoPoint> points) {
    _glide
      ..clear()
      ..route.addAll(points)
      ..finish();
    return _drawAll();
  }

  /// One frame of the glide. A slow map skips frames instead of piling them up.
  Future<void> _onFrame() async {
    final map = _map;
    if (_drawing || map == null) return;
    _drawing = true;
    try {
      final passed = _glide.step(DateTime.now());
      if (!_glide.isMoving) {
        _timer?.cancel();
        _timer = null;
      }
      await map.setGeoJsonSource('pos-src', _markerGeoJson());
      if (passed) await map.setGeoJsonSource('route-src', _routeGeoJson());
      // The marker moves in small steps already, so the camera needs no animation of its own.
      if (following.value) await _moveCamera(animate: false);
    } finally {
      _drawing = false;
    }
  }

  Future<void> _drawAll() async {
    final map = _map;
    if (!_styleReady || !_visible || map == null) return;
    await map.setGeoJsonSource('zone-src', _zoneGeoJson());
    await map.setGeoJsonSource('route-src', _routeGeoJson());
    await map.setGeoJsonSource('pos-src', _markerGeoJson());
    if (_shotDue) {
      await _playShot();
    } else if (following.value) {
      await _moveCamera(animate: true);
    }
  }

  Future<void> _playShot() async {
    final map = _map;
    final position = _glide.position;
    if (!_shotDue || !_styleReady || !_visible) return;
    if (map == null || position == null) return;
    _shotDue = false;
    final duration = _zoomedIn ? _shotDuration : _firstFlight;
    _zoomedIn = true;

    final here = LatLng(position.lat, position.lng);
    final CameraPosition camera;
    switch (_shot) {
      case _Shot.position:
        camera = CameraPosition(target: here, zoom: _followZoom);
      case _Shot.wholeRoute:
        final frame = frameRoute(
          _glide.route.isEmpty ? [position] : _glide.route,
          size: viewport,
          padding: _hudSpace,
        );
        camera = CameraPosition(
          target: LatLng(frame.target.lat, frame.target.lng),
          zoom: frame.zoom,
        );
    }
    final update = CameraUpdate.newCameraPosition(camera);
    final calm = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (calm) {
      await map.moveCamera(update);
    } else {
      _shotEnds = DateTime.now().add(duration);
      await map.animateCamera(update, duration: duration);
    }
  }

  Future<void> _moveCamera({required bool animate}) async {
    // Following the marker would cut a running flight short.
    if (_shotEnds?.isAfter(DateTime.now()) ?? false) return;
    final map = _map;
    final position = _glide.position;
    if (!_styleReady || map == null || position == null) return;
    final target = LatLng(position.lat, position.lng);
    // Keep the zoom the user chose while following.
    final update = _zoomedIn
        ? CameraUpdate.newLatLng(target)
        : CameraUpdate.newLatLngZoom(target, _followZoom);
    final duration = _zoomedIn
        ? const Duration(milliseconds: 450)
        : _firstFlight;
    _zoomedIn = true;
    if (animate) {
      _shotEnds = DateTime.now().add(duration);
      await map.animateCamera(update, duration: duration);
    } else {
      await map.moveCamera(update);
    }
  }

  // ── GeoJSON, which wants [longitude, latitude] ──

  /// The marker's source has three kinds of features, one for each layer.
  static List<Object> _kindIs(String kind) => [
    '==',
    ['get', 'kind'],
    kind,
  ];

  static List<double> _json(GeoPoint p) => [p.lng, p.lat];

  Map<String, dynamic> _routeGeoJson() => _collection([
    if (_glide.reached > 1)
      _line(_glide.route.take(_glide.reached).map(_json).toList()),
  ]);

  Map<String, dynamic> _markerGeoJson() {
    final position = _glide.position;
    return _collection([
      if (position != null) ...[
        if (_glide.isMoving && _glide.reached > 0)
          _line([_json(_glide.route[_glide.reached - 1]), _json(position)]),
        {
          'type': 'Feature',
          'properties': _parked || _glide.bearing == null
              ? {'kind': 'dot'}
              : {'kind': 'arrow', 'bearing': _glide.bearing},
          'geometry': {'type': 'Point', 'coordinates': _json(position)},
        },
      ],
    ]);
  }

  Map<String, dynamic> _zoneGeoJson() => _collection([
    if (_parkedAt case final centre?)
      {
        'type': 'Feature',
        'properties': <String, dynamic>{},
        'geometry': {
          'type': 'Polygon',
          'coordinates': [
            circleAround(centre, _parkedZoneMetres).map(_json).toList(),
          ],
        },
      },
  ]);

  static Map<String, dynamic> _line(List<List<double>> coordinates) => {
    'type': 'Feature',
    'properties': {'kind': 'line'},
    'geometry': {'type': 'LineString', 'coordinates': coordinates},
  };

  static Map<String, dynamic> _collection(
    List<Map<String, dynamic>> features,
  ) => {'type': 'FeatureCollection', 'features': features};
}
