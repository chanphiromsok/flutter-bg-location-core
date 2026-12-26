import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'marker_glide.dart';
import 'position_arrow.dart';
import 'route_frame.dart';

/// One recorded location fix with optional metadata for map inspection.
typedef RouteFix = ({
  double lat,
  double lng,
  double? accuracyM,
  double? speedMps,
  int? timestampMs,
  String? motionState,
});

/// Snapshot of a tapped recorded fix, including the gap from the previous point.
typedef RecordedFix = ({
  int index,
  int total,
  double lat,
  double lng,
  double? accuracyM,
  double? speedMps,
  int? timestampMs,
  String? motionState,
  double? gapMetres,
  Duration? gapDuration,
});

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
  LiveMapController({
    bool deferLoad = false,
    this.unloadDelay,
    @visibleForTesting this._now = DateTime.now,
  }) : _canLoad = !deferLoad,
       loaded = ValueNotifier(!deferLoad && _startsOnScreen);

  final DateTime Function() _now;

  /// Optional override for how long the map stays warm in the background before tearing down MapLibre.
  /// Defaults to 2 minutes on Android (keeps short screen locks warm) and immediate (`Duration.zero`)
  /// on iOS so `MLNMapView` is released before iOS enters `paused` / Jetsam background limits.
  final Duration? unloadDelay;

  Duration get _effectiveUnloadDelay =>
      unloadDelay ??
      (defaultTargetPlatform == TargetPlatform.iOS
          ? Duration.zero
          : const Duration(minutes: 2));

  static const _followZoom = 16.5;
  static const _shotDuration = Duration(milliseconds: 700);

  /// From the whole world down to the first position.
  static const _firstFlight = Duration(milliseconds: 1600);

  /// Kept free for the HUD when the whole route is shown.
  static const _hudSpace = EdgeInsets.fromLTRB(48, 150, 48, 360);

  /// Every frame draws the whole map again, which is most of what this app costs. At city speed this moves it by about one
  /// pixel at a time.
  static const _frame = Duration(milliseconds: 66);

  /// Smaller moves cannot be seen: on foot most frames are left out.
  static const _smallestMoveMetres = 0.3;
  static const _smallestTurnDegrees = 1.0;

  /// The newest points travel with the marker, so that a long route is only sent again after this many.
  static const _tailPoints = 50;

  /// The smallest exit fence the systems accept, which is what the engine places around a parked phone.
  static const _parkedZoneMetres = 100.0;

  /// Forgiving finger radius in logical pixels when tapping a recorded fix dot.
  static const _tapRadiusPx = 28.0;

  /// Whether the camera stays on the position. Ends when the user moves the map, until [recenter].
  final following = ValueNotifier(true);

  /// The recorded fix currently selected on the map, or null when nothing is inspected.
  final selectedFix = ValueNotifier<RecordedFix?>(null);

  /// Whether the map exists at all. Android frees its memory after staying in the background.
  ///
  /// iOS cannot: Flutter lets go of a native view with the next frame, and iOS allows no drawing in the background.
  final ValueNotifier<bool> loaded;

  /// Where the next map opens: where the user left the last one.
  CameraPosition startCamera = const CameraPosition(target: LatLng(0, 0));

  bool _canLoad;
  final _glide = MarkerGlide();
  final _meta = <RouteFix>[];
  int? _selectedIndex;
  MapLibreMapController? _map;
  bool _styleReady = false;
  bool _zoomedIn = false;

  bool _visible = _startsOnScreen;
  bool _drawing = false;
  Timer? _timer;
  Timer? _unloadTimer;

  /// What the map shows now: the points in the route's source, and the marker.
  int _sentPoints = 0;
  GeoPoint? _drawnAt;
  double? _drawnBearing;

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
    _unloadTimer?.cancel();
    _map = null;
    _styleReady = false;
    following.dispose();
    selectedFix.dispose();
    loaded.dispose();
  }

  /// Sets the initial camera before the map mounts so cold start opens directly at the last fix instead of `(0, 0)`.
  void seedStartCamera({
    required double lat,
    required double lng,
    double zoom = _followZoom,
  }) {
    if (loaded.value || _zoomedIn) return;
    startCamera = CameraPosition(target: LatLng(lat, lng), zoom: zoom);
    _zoomedIn = true;
  }

  /// Allows a deferred map to mount as soon as the screen is visible.
  void allowLoad() {
    if (_canLoad) return;
    _canLoad = true;
    if (_visible) loaded.value = true;
  }

  /// The system can also start the app in the background.
  static bool get _startsOnScreen =>
      switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden || AppLifecycleState.paused => false,
        _ => true,
      };

  bool get visible => _visible;

  /// Off screen nothing is animated or drawn: the engine keeps recording for hours there.
  set visible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    _timer?.cancel();
    _timer = null; // or the next fix would not start it again
    _glide.finish();
    if (visible) {
      _unloadTimer?.cancel();
      _unloadTimer = null;
      if (_canLoad) loaded.value = true;
      unawaited(_drawAll());
    } else {
      _unloadTimer?.cancel();
      _unloadTimer = null;
      final delay = _effectiveUnloadDelay;
      if (delay <= Duration.zero) {
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          unloadNow();
        } else {
          unawaited(_unload());
        }
      } else {
        _unloadTimer = Timer(delay, () => unawaited(_unload()));
      }
    }
  }

  /// Immediately releases MapLibre (used on iOS backgrounding, force-quit/detach, and memory pressure).
  ///
  /// Flushes the dirty widget subtree directly via `buildScope` + `finalizeTree` so the native
  /// `MLNMapView` / `MapLibreMap` platform view is disposed immediately in the background without
  /// scheduling a GPU/Metal raster frame.
  void unloadNow() {
    _unloadTimer?.cancel();
    _unloadTimer = null;
    if (!loaded.value) return;
    final pos = _glide.position;
    if (_zoomedIn && pos != null) {
      startCamera = CameraPosition(
        target: LatLng(pos.lat, pos.lng),
        zoom: _followZoom,
      );
    }
    _map = null;
    _styleReady = false;
    _drawing = false;
    loaded.value = false;
    _flushUnloadTree();
  }

  void _flushUnloadTree() {
    final binding = WidgetsBinding.instance;
    // Flutter stops vsync ticks on backgrounding, and iOS's `FlutterPlatformViewsController`
    // only drains `_viewsToDispose` (triggering `MapLibreMapController.deinit`) when a frame
    // is actually drawn and submitted. Calling `handleBeginFrame` + `handleDrawFrame`
    // synchronously inside `onHide` tears down the `UiKitView` before iOS enters `paused`.
    if (binding.schedulerPhase == SchedulerPhase.idle) {
      binding.handleBeginFrame(null);
      binding.handleDrawFrame();
    } else {
      binding.scheduleWarmUpFrame();
    }
  }

  Future<void> _unload() async {
    CameraPosition? camera;
    try {
      camera = await _map?.queryCameraPosition().timeout(
        const Duration(milliseconds: 100),
      );
    } catch (_) {}
    if (_visible || !loaded.value) return;
    final pos = _glide.position;
    if (_zoomedIn && camera != null) {
      startCamera = camera;
    } else if (_zoomedIn && pos != null) {
      startCamera = CameraPosition(
        target: LatLng(pos.lat, pos.lng),
        zoom: _followZoom,
      );
    }
    _map = null;
    _styleReady = false;
    _drawing = false;
    loaded.value = false;
    _flushUnloadTree();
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
      enableInteraction: false,
    );
    await map.addLineLayer(
      'zone-src',
      'zone-edge',
      const LineLayerProperties(
        lineColor: '#2D6BFF',
        lineWidth: 2.5,
        lineDasharray: [2, 1.5],
      ),
      enableInteraction: false,
    );

    // The route and the marker are two sources, so that a frame of the marker never sends the whole route again. The marker's
    // source also has the newest piece of the line and its recorded fix dots.
    const guideLine = LineLayerProperties(
      lineColor: '#2D6BFF',
      lineWidth: 2.5,
      lineOpacity: 0.45,
      lineDasharray: [2, 2],
    );
    const fixDots = CircleLayerProperties(
      circleRadius: [
        'interpolate',
        ['linear'],
        ['zoom'],
        11,
        3.0,
        14,
        4.5,
        17,
        6.5,
      ],
      circleColor: '#2D6BFF',
      circleStrokeWidth: 2.0,
      circleStrokeColor: '#FFFFFF',
    );
    await map.addGeoJsonSource('route-src', _routeGeoJson());
    await map.addLineLayer(
      'route-src',
      'route-line',
      guideLine,
      filter: _kindIs('line'),
      enableInteraction: false,
    );
    await map.addCircleLayer(
      'route-src',
      'route-dots',
      fixDots,
      filter: _kindIs('fix'),
      enableInteraction: false,
    );
    await map.addGeoJsonSource('pos-src', _markerGeoJson());
    await map.addLineLayer(
      'pos-src',
      'pos-line',
      guideLine,
      filter: _kindIs('line'),
      enableInteraction: false,
    );
    await map.addCircleLayer(
      'pos-src',
      'pos-dots',
      fixDots,
      filter: _kindIs('fix'),
      enableInteraction: false,
    );
    await map.addCircleLayer(
      'pos-src',
      'pos-selected',
      const CircleLayerProperties(
        circleRadius: 10.0,
        circleColor: '#FF3B5C',
        circleStrokeWidth: 3.0,
        circleStrokeColor: '#0E1320',
      ),
      filter: _kindIs('selected'),
      enableInteraction: false,
    );
    await map.addCircleLayer(
      'pos-src',
      'pos-halo',
      const CircleLayerProperties(
        circleRadius: 26.0,
        circleColor: '#2D6BFF',
        circleOpacity: 0.18,
      ),
      filter: ['any', _kindIs('dot'), _kindIs('arrow')],
      enableInteraction: false,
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
      enableInteraction: false,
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
      enableInteraction: false,
    );
    if (map != _map) return; // unloaded meanwhile
    _styleReady = true;
    await _drawAll(); // whatever arrived meanwhile
  }

  /// Adds a fix of a trip. The marker glides to it.
  void pushFix({
    required double lat,
    required double lng,
    double? accuracyM,
    double? speedMps,
    int? timestampMs,
    String? motionState,
  }) {
    final animate = _visible && _styleReady;
    _meta.add((
      lat: lat,
      lng: lng,
      accuracyM: accuracyM,
      speedMps: speedMps,
      timestampMs: timestampMs,
      motionState: motionState,
    ));
    _glide.add((lat: lat, lng: lng), _now(), animate: animate);
    if (_selectedIndex case final idx?) {
      selectedFix.value = _buildRecordedFix(idx);
    }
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
    if (_parked) _parkedAt = _glide.position;
    // Avoid resending the entire committed route source on every parked still-fix.
    return _drawAll(routeChanged: _sentPoints != _glide.reached);
  }

  /// Replaces the route, oldest point first.
  Future<void> setRoute(Iterable<GeoPoint> points) => setRouteFixes(
    points.map(
      (p) => (
        lat: p.lat,
        lng: p.lng,
        accuracyM: null,
        speedMps: null,
        timestampMs: null,
        motionState: null,
      ),
    ),
  );

  /// Replaces the route with full recorded fix metadata, oldest point first.
  Future<void> setRouteFixes(Iterable<RouteFix> fixes) {
    _sentPoints = 0;
    _selectedIndex = null;
    selectedFix.value = null;
    _meta
      ..clear()
      ..addAll(fixes);
    _glide
      ..clear()
      ..route.addAll(_meta.map((f) => (lat: f.lat, lng: f.lng)))
      ..finish();
    if (_parked && _glide.position != null) _parkedAt = _glide.position;
    return _drawAll();
  }

  /// Merges reloaded stored fixes onto the in-memory route so mid-ride uploads do not cut off the earlier trail.
  Future<void> mergeRouteFixes(Iterable<RouteFix> fixes) {
    final incoming = fixes.toList();
    if (incoming.isEmpty) return Future.value();
    if (_meta.isEmpty) return setRouteFixes(incoming);

    final firstIncomingTs = incoming.first.timestampMs;
    final lastExistingTs = _meta.last.timestampMs;
    if (firstIncomingTs == null || lastExistingTs == null) {
      return setRouteFixes(incoming);
    }

    // Keep any already-uploaded prefix from this same trip that precedes the oldest stored fix.
    final prefix = <RouteFix>[
      for (final existing in _meta)
        if (existing.timestampMs != null &&
            existing.timestampMs! < firstIncomingTs)
          existing,
    ];
    if (prefix.isEmpty) return setRouteFixes(incoming);
    return setRouteFixes([...prefix, ...incoming]);
  }

  /// Selects the closest recorded fix within a finger tap of [tap], or clears selection on empty map.
  Future<bool> onMapTap(LatLng tap) async {
    if (_glide.reached == 0) {
      await clearSelection();
      return false;
    }
    final zoom = (await _map?.queryCameraPosition())?.zoom ?? _followZoom;
    // Re-read after `await`: a route reload during the platform call may shrink `_glide.route`.
    final reached = _glide.reached;
    if (reached == 0) {
      await clearSelection();
      return false;
    }
    // MapLibre uses 512 px tiles: 40075016.686 / 512 = 78271.51696 m/px at zoom 0.
    final metresPerPixel =
        78271.51696 * cos(tap.latitude * pi / 180).abs() / pow(2, zoom);
    final maxMetres = max(_tapRadiusPx * metresPerPixel, 8.0);
    final target = (lat: tap.latitude, lng: tap.longitude);

    int? bestIndex;
    var bestDistance = double.infinity;
    for (var i = 0; i < reached; i++) {
      final d = metresBetween(target, _glide.route[i]);
      if (d <= maxMetres && d < bestDistance) {
        bestDistance = d;
        bestIndex = i;
      }
    }
    if (bestIndex == null) {
      await clearSelection();
      return false;
    }
    await _selectIndex(bestIndex, pan: false);
    return true;
  }

  /// Moves the selection to the previous or next recorded fix and pans to it.
  Future<void> stepSelectedFix(int delta) async {
    final reached = _glide.reached;
    final current = _selectedIndex;
    if (current == null || reached == 0) return;
    final next = (current + delta).clamp(0, reached - 1);
    if (next == current) return;
    await _selectIndex(next, pan: true);
  }

  Future<void> clearSelection() async {
    if (_selectedIndex == null && selectedFix.value == null) return;
    _selectedIndex = null;
    selectedFix.value = null;
    final map = _map;
    if (_styleReady && _visible && map != null) {
      await _sendMarker(map);
    }
  }

  Future<void> _selectIndex(int index, {required bool pan}) async {
    _selectedIndex = index;
    selectedFix.value = _buildRecordedFix(index);
    final map = _map;
    if (!_styleReady || !_visible || map == null) return;
    await _sendMarker(map);
    if (pan) {
      onUserMove();
      final p = _glide.route[index];
      await map.animateCamera(
        CameraUpdate.newLatLng(LatLng(p.lat, p.lng)),
        duration: const Duration(milliseconds: 300),
      );
    }
  }

  RecordedFix _buildRecordedFix(int index) {
    final fix = _meta[index];
    double? gapMetres;
    Duration? gapDuration;
    if (index > 0) {
      final prev = _meta[index - 1];
      gapMetres = metresBetween(
        (lat: prev.lat, lng: prev.lng),
        (lat: fix.lat, lng: fix.lng),
      );
      if (prev.timestampMs != null && fix.timestampMs != null) {
        final dt = fix.timestampMs! - prev.timestampMs!;
        if (dt >= 0) gapDuration = Duration(milliseconds: dt);
      }
    }
    return (
      index: index,
      total: _glide.reached,
      lat: fix.lat,
      lng: fix.lng,
      accuracyM: fix.accuracyM,
      speedMps: fix.speedMps,
      timestampMs: fix.timestampMs,
      motionState: fix.motionState,
      gapMetres: gapMetres,
      gapDuration: gapDuration,
    );
  }

  /// One frame of the glide. A slow map skips frames instead of piling them up.
  Future<void> _onFrame() async {
    final map = _map;
    if (_drawing || map == null) return;
    _drawing = true;
    try {
      _glide.step(_now());
      if (!_glide.isMoving) {
        _timer?.cancel();
        _timer = null;
      }
      if (_glide.isMoving && !_movedVisibly) return;
      // The route first: the marker's piece of line starts where it ends.
      if (_glide.reached - _sentPoints >= _tailPoints) await _sendRoute(map);
      await _sendMarker(map);
      // The marker moves in small steps already, so the camera needs no animation of its own.
      if (following.value) await _moveCamera(animate: false);
    } finally {
      _drawing = false;
    }
  }

  bool get _movedVisibly {
    final from = _drawnAt;
    final to = _glide.position;
    if (from == null || to == null) return true;
    final before = _drawnBearing;
    final now = _glide.bearing;
    if (before == null || now == null) return true;
    final turn = ((now - before + 540) % 360 - 180).abs();
    return turn >= _smallestTurnDegrees ||
        metresBetween(from, to) >= _smallestMoveMetres;
  }

  Future<void> _sendRoute(MapLibreMapController map) {
    _sentPoints = _glide.reached;
    return map.setGeoJsonSource('route-src', _routeGeoJson());
  }

  Future<void> _sendMarker(MapLibreMapController map) {
    _drawnAt = _glide.position;
    _drawnBearing = _glide.bearing;
    return map.setGeoJsonSource('pos-src', _markerGeoJson());
  }

  Future<void> _drawAll({bool routeChanged = true}) async {
    final map = _map;
    if (!_styleReady || !_visible || map == null) return;
    await map.setGeoJsonSource('zone-src', _zoneGeoJson());
    if (routeChanged) await _sendRoute(map);
    await _sendMarker(map);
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
      _shotEnds = _now().add(duration);
      await map.animateCamera(update, duration: duration);
    }
  }

  Future<void> _moveCamera({required bool animate}) async {
    // Following the marker would cut a running flight short.
    if (_shotEnds?.isAfter(_now()) ?? false) return;
    final map = _map;
    final position = _glide.position;
    if (!_styleReady || !_visible || map == null || position == null) return;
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
      _shotEnds = _now().add(duration);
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
    if (_sentPoints > 1)
      _line(_glide.route.take(_sentPoints).map(_json).toList()),
    for (var i = 0; i < _sentPoints; i++) _fixDot(_glide.route[i], i),
  ]);

  Map<String, dynamic> _markerGeoJson() {
    final position = _glide.position;
    final tail = [
      if (_sentPoints > 0)
        ..._glide.route.getRange(_sentPoints - 1, _glide.reached),
      if (_glide.isMoving) ?position,
    ];
    final selected =
        _selectedIndex != null && _selectedIndex! < _glide.reached
        ? _glide.route[_selectedIndex!]
        : null;
    return _collection([
      if (position != null) ...[
        if (tail.length > 1) _line(tail.map(_json).toList()),
        for (var i = _sentPoints; i < _glide.reached; i++)
          _fixDot(_glide.route[i], i),
        if (selected != null)
          {
            'type': 'Feature',
            'properties': {'kind': 'selected'},
            'geometry': {'type': 'Point', 'coordinates': _json(selected)},
          },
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

  static Map<String, dynamic> _fixDot(GeoPoint p, int index) => {
    'type': 'Feature',
    'properties': {'kind': 'fix', 'index': index},
    'geometry': {'type': 'Point', 'coordinates': _json(p)},
  };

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
