import 'dart:convert';
import 'dart:io';

import 'package:bg_location_example/features/tracking/map/live_map_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every font of the map style can draw Khmer', () {
    final style = jsonDecode(File(kMapStyle).readAsStringSync()) as Map;
    final faces = style['font-faces'] as Map;
    final used = {
      for (final layer in style['layers'] as List)
        ...?((layer as Map)['layout'] as Map?)?['text-font'] as List?,
    };
    expect(used, isNotEmpty);
    for (final font in used) {
      expect(
        ((faces[font] as List).single as Map)['unicode-range'],
        contains('U+1780-17FF'),
        reason: '$font',
      );
    }
  });
}
