import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// A message turned into a dot-matrix bitmap that scrolls across the assistant's face like an LED sign.
/// Works for any script (Arabic too) because the letters are rendered once and sampled into dots.
class LedText {
  static const rows = 9, cols = 26;
  static const speed = 13.0; // dots per second
  final int w;
  final Uint8List on;
  final bool rtl;
  LedText._(this.w, this.on, this.rtl);

  /// seconds the whole message needs to cross the screen
  double get seconds => (cols + w) / speed;

  bool lit(int x, int y) => x >= 0 && x < w && y >= 0 && y < rows && on[y * w + x] == 1;

  /// x of the text's first dot on the screen, [t] seconds after it started
  double offset(double t) => rtl ? -w + t * speed : cols - t * speed;

  static Future<LedText?> make(String text) async {
    try {
      final t = text.replaceAll('\n', ' ').trim();
      if (t.isEmpty) return null;
      final ar = RegExp(r'[\u0600-\u06FF]').hasMatch(t);
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: ar ? 'BalooBhaijaan2' : 'Inter', fontFamilyFallback: const ['BalooBhaijaan2'], fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, height: 1.0)),
        textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      final w = tp.width.ceil() + 2;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      tp.paint(c, Offset(1, (rows - tp.height) / 2));
      final img = await rec.endRecording().toImage(w, rows);
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bd == null) return null;
      final px = bd.buffer.asUint8List();
      final on = Uint8List(w * rows);
      for (int i = 0; i < w * rows; i++) {
        on[i] = px[i * 4 + 3] > 95 ? 1 : 0;
      }
      return LedText._(w, on, ar);
    } catch (_) {
      return null;
    }
  }

  /// Draws the sign inside [area]: faint unlit dots everywhere and the lit dots of the message.
  void paint(Canvas canvas, Rect area, double elapsed, Color color, {double alpha = 1, double blur = 3}) {
    final pitch = area.width / cols;
    final top = area.center.dy - rows * pitch / 2 + pitch / 2;
    final off = offset(elapsed).floorToDouble();
    final dim = <Offset>[];
    final lit = <Offset>[];
    for (int y = 0; y < rows; y++) {
      for (int x = 0; x < cols; x++) {
        final p = Offset(area.left + (x + 0.5) * pitch, top + y * pitch);
        dim.add(p);
        if (lit_(x - off.toInt(), y)) lit.add(p);
      }
    }
    final d = pitch * 0.74;
    canvas.drawPoints(ui.PointMode.points, dim, Paint()..strokeCap = StrokeCap.round..strokeWidth = d..color = color.withOpacity(0.07 * alpha));
    if (lit.isEmpty) return;
    canvas.drawPoints(ui.PointMode.points, lit, Paint()..strokeCap = StrokeCap.round..strokeWidth = d * 1.9..color = color.withOpacity(0.5 * alpha)..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    canvas.drawPoints(ui.PointMode.points, lit, Paint()..strokeCap = StrokeCap.round..strokeWidth = d..color = color.withOpacity(alpha));
  }

  bool lit_(int x, int y) => lit(x, y);
}
