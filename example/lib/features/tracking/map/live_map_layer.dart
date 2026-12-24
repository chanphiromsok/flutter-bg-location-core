import 'dart:math';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import 'live_map_controller.dart';

class LiveMapLayer extends StatelessWidget {
  const LiveMapLayer({
    required this.controller,
    required this.onError,
    super.key,
  });

  final LiveMapController controller;

  /// The map did not take a layer: without this it would just stay empty.
  final void Function(Object error) onError;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Listener(
      onPointerMove: (_) => controller.onUserMove(),
      child: LayoutBuilder(
        builder: (_, constraints) {
          controller.viewport = constraints.biggest;
          return _map;
        },
      ),
    ),
  );

  Widget get _map => MapLibreMap(
    styleString: kMapStyle,
    initialCameraPosition: const CameraPosition(target: LatLng(0, 0)),
    // The engine owns GPS: the map only draws the points it is given.
    myLocationEnabled: false,
    compassEnabled: false,
    tiltGesturesEnabled: false,
    // Above the dock: the map data's license asks for a visible credit.
    attributionButtonPosition: AttributionButtonPosition.bottomLeft,
    attributionButtonMargins: const Point(16, 200),
    onMapCreated: controller.attach,
    onStyleLoadedCallback: () => controller.onStyleLoaded().catchError(onError),
  );
}
