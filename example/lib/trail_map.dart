import 'dart:async';

import 'package:bg_location_core/bg_location_core.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

/// Free vector style that needs no key.
const _styleUrl = 'https://tiles.openfreemap.org/styles/liberty';

/// Today's trail from the engine's own store, extended live by new fixes, with a dot for the latest position.
///
/// The trail comes from the engine, not from this widget: it keeps recording while the app is closed, and the map
/// simply reads it back when you open it. If the style can't load (no internet), the trail is still tracked and
/// drawn as soon as the style is available.
class TrailMap extends StatefulWidget {
  const TrailMap({required this.bg, super.key});

  final BgLocation bg;

  @override
  State<TrailMap> createState() => _TrailMapState();
}

class _TrailMapState extends State<TrailMap> {
  MapLibreMapController? _map;
  Line? _line;
  Circle? _dot;
  StreamSubscription<LocationRecord>? _sub;
  final _points = <LatLng>[];
  bool _styleReady = false;
  bool _follow = true;
  bool _drawing = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.bg.onLocation.listen(_onFix);
    _loadToday();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _loadToday() async {
    try {
      final now = DateTime.now();
      final midnight = DateTime(
        now.year,
        now.month,
        now.day,
      ).millisecondsSinceEpoch;
      // The engine returns stored fixes newest first; the trail needs them in time order.
      final all = await widget.bg.getLocations(limit: 20000);
      final today = all.where((r) => r.timestamp >= midnight).toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      _points
        ..clear()
        ..addAll(today.map((r) => LatLng(r.latitude, r.longitude)));
      await _draw(fit: true);
    } catch (_) {
      // The Tracking tab shows engine errors; an empty map is fine here.
    }
  }

  void _onFix(LocationRecord r) {
    _points.add(LatLng(r.latitude, r.longitude));
    _draw();
  }

  Future<void> _onStyleLoaded() async {
    _styleReady = true;
    await _draw(fit: true);
  }

  /// Redraws the trail and the dot. Overlapping calls collapse into one more pass.
  Future<void> _draw({bool fit = false}) async {
    final map = _map;
    if (map == null || !_styleReady) return;
    if (_drawing) {
      _dirty = true;
      return;
    }
    _drawing = true;
    try {
      do {
        _dirty = false;
        if (_points.length >= 2) {
          if (_line == null) {
            _line = await map.addLine(
              LineOptions(
                geometry: List.of(_points),
                lineColor: '#0F766E',
                lineWidth: 4,
                lineOpacity: 0.9,
              ),
            );
          } else {
            await map.updateLine(
              _line!,
              LineOptions(geometry: List.of(_points)),
            );
          }
        }
        if (_points.isNotEmpty) {
          final last = _points.last;
          if (_dot == null) {
            _dot = await map.addCircle(
              CircleOptions(
                geometry: last,
                circleRadius: 7,
                circleColor: '#E11D48',
                circleStrokeColor: '#FFFFFF',
                circleStrokeWidth: 2,
              ),
            );
          } else {
            await map.updateCircle(_dot!, CircleOptions(geometry: last));
          }
          if (fit) {
            await _fit();
          } else if (_follow) {
            await map.animateCamera(CameraUpdate.newLatLng(last));
          }
        }
      } while (_dirty);
    } finally {
      _drawing = false;
    }
  }

  Future<void> _fit() async {
    final map = _map;
    if (map == null || _points.isEmpty) return;
    if (_points.length == 1) {
      await map.animateCamera(CameraUpdate.newLatLngZoom(_points.first, 16));
      return;
    }
    final lats = _points.map((p) => p.latitude);
    final lngs = _points.map((p) => p.longitude);
    final bounds = LatLngBounds(
      southwest: LatLng(
        lats.reduce((a, b) => a < b ? a : b),
        lngs.reduce((a, b) => a < b ? a : b),
      ),
      northeast: LatLng(
        lats.reduce((a, b) => a > b ? a : b),
        lngs.reduce((a, b) => a > b ? a : b),
      ),
    );
    await map.animateCamera(
      CameraUpdate.newLatLngBounds(
        bounds,
        left: 48,
        top: 48,
        right: 48,
        bottom: 48,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      MapLibreMap(
        styleString: _styleUrl,
        initialCameraPosition: const CameraPosition(
          target: LatLng(0, 0),
          zoom: 1.5,
        ),
        onMapCreated: (c) => _map = c,
        onStyleLoadedCallback: _onStyleLoaded,
        compassEnabled: true,
      ),
      Positioned(
        right: 12,
        bottom: 12,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton.small(
              heroTag: 'fit',
              tooltip: 'Fit the whole trail',
              onPressed: _fit,
              child: const Icon(Icons.zoom_out_map),
            ),
            const SizedBox(height: 8),
            FloatingActionButton.small(
              heroTag: 'follow',
              tooltip: _follow ? 'Following the latest fix' : 'Not following',
              backgroundColor: _follow
                  ? Theme.of(context).colorScheme.primaryContainer
                  : null,
              onPressed: () => setState(() => _follow = !_follow),
              child: Icon(
                _follow ? Icons.my_location : Icons.location_disabled,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
