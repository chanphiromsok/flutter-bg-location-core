import 'dart:typed_data';
import 'dart:ui';

/// The navigation arrow, pointing north, as a PNG: the map turns it to the direction of travel.
Future<Uint8List> drawPositionArrow() async {
  const size = 40.0;
  final ratio = PlatformDispatcher.instance.views.first.devicePixelRatio;
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..scale(ratio);

  final arrow = Path()
    ..moveTo(size / 2, 4) // tip
    ..lineTo(size - 7, size - 6)
    ..lineTo(size / 2, size - 13) // notch
    ..lineTo(7, size - 6)
    ..close();
  Paint outline(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round;

  canvas
    ..drawPath(
      arrow.shift(const Offset(0, 2)),
      outline(const Color(0x33000000), 6),
    )
    ..drawPath(arrow, outline(const Color(0xFFFFFFFF), 6))
    ..drawPath(arrow, outline(const Color(0xFF2D6BFF), 1.5))
    ..drawPath(arrow, Paint()..color = const Color(0xFF2D6BFF));

  final pixels = (size * ratio).ceil();
  final picture = recorder.endRecording();
  final image = await picture.toImage(pixels, pixels);
  final png = await image.toByteData(format: ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return png!.buffer.asUint8List();
}
