import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Paints the dream poster texture: dark navy paper, a thin teal frame,
/// a small "MY DREAM" label and the dream itself, sized to fill the
/// poster so short dreams read from across the room.
Future<ui.Image> paintDreamPoster(
  String dream, {
  required double aspect,
  int width = 1024,
}) async {
  final w = width.toDouble();
  final h = (w / aspect).roundToDouble();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
  final pad = w * .06;

  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()..color = const Color(0xff111d33),
  );
  canvas.drawRect(
    Rect.fromLTWH(pad / 2, pad / 2, w - pad, h - pad),
    Paint()
      ..color = const Color(0xff8fd8c8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .008,
  );

  final label = TextPainter(
    text: TextSpan(
      text: 'MY DREAM',
      style: TextStyle(
        color: const Color(0xff8fd8c8),
        fontSize: h * .09,
        letterSpacing: h * .02,
        fontWeight: FontWeight.w700,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: w - pad * 2);
  label.paint(canvas, Offset((w - label.width) / 2, pad * 1.4));

  // The largest size at which the dream fits the space under the label.
  final top = pad * 1.4 + label.height + h * .05;
  final boxW = w - pad * 3;
  final boxH = h - top - pad * 1.4;
  TextPainter body(double size) => TextPainter(
    text: TextSpan(
      text: dream,
      style: TextStyle(
        color: const Color(0xfff4f1ea),
        fontSize: size,
        height: 1.1,
        fontWeight: FontWeight.w700,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: boxW);
  var size = h * .34;
  var text = body(size);
  while (size > 12 && (text.height > boxH || text.width > boxW)) {
    size *= .92;
    text = body(size);
  }
  text.paint(
    canvas,
    Offset((w - text.width) / 2, top + (boxH - text.height) / 2),
  );

  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  picture.dispose();
  return image;
}
