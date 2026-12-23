import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Transforme une photo en autocollant : carre 512x512 aux coins arrondis,
/// avec un texte facultatif (blanc a contour noir) en bas.
class StickerMaker {
  static const double size = 512;

  static Future<Uint8List> make(Uint8List source, {String caption = ''}) async {
    final codec = await ui.instantiateImageCodec(source);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    final side = math.min(img.width, img.height).toDouble();
    final src = Rect.fromLTWH(
        (img.width - side) / 2, (img.height - side) / 2, side, side);
    const dst = Rect.fromLTWH(0, 0, size, size);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(dst, const Radius.circular(96)));
    canvas.drawImageRect(
        img, src, dst, Paint()..filterQuality = FilterQuality.high);
    canvas.restore();

    final text = caption.trim();
    if (text.isNotEmpty) _drawCaption(canvas, text);

    final picture = recorder.endRecording();
    final out = await picture.toImage(size.toInt(), size.toInt());
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  static TextPainter _painter(String text, {Paint? stroke}) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 60,
          fontWeight: FontWeight.w900,
          color: stroke == null ? Colors.white : null,
          foreground: stroke,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: size - 60);
  }

  static void _drawCaption(Canvas canvas, String text) {
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black;
    final outline = _painter(text, stroke: strokePaint);
    final fill = _painter(text);
    final offset = Offset((size - fill.width) / 2, size - fill.height - 28);
    outline.paint(canvas, offset);
    fill.paint(canvas, offset);
  }
}
