import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'theme.dart';

enum BotMood { idle, happy, worried, focused, sleepy, surprised }

/// Sabaar's little assistant: a round-cornered screen head with a cactus sprout on top.
/// It blinks, looks around, bobs, hops and shows a face that matches what is going on in the app.
class BotHead extends StatefulWidget {
  final double size;
  final BotMood mood;
  final Offset look; // -1..1 where the eyes look
  final bool dragging;
  const BotHead({super.key, required this.size, this.mood = BotMood.idle, this.look = Offset.zero, this.dragging = false});
  @override
  State<BotHead> createState() => _BotHeadState();
}

class _BotHeadState extends State<BotHead> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  final ValueNotifier<double> t = ValueNotifier(0);
  final rnd = math.Random();
  double nextBlink = 2.5, blinkAt = -1, nextLook = 1.5, nextHop = 7, hopAt = -9;
  Offset wander = Offset.zero;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((el) {
      final s = el.inMicroseconds / 1e6;
      if (s > nextBlink) {
        blinkAt = s;
        nextBlink = s + 2.5 + rnd.nextDouble() * 3;
      }
      if (s > nextLook) {
        wander = Offset((rnd.nextDouble() - 0.5) * 1.6, (rnd.nextDouble() - 0.5) * 0.9);
        nextLook = s + 1.2 + rnd.nextDouble() * 2.5;
      }
      if (s > nextHop) {
        hopAt = s;
        nextHop = s + 8 + rnd.nextDouble() * 8;
      }
      t.value = s;
    })..start();
  }

  @override
  void dispose() {
    ticker.dispose();
    t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _BotPainter(
            clock: t,
            mood: widget.mood,
            look: widget.look == Offset.zero ? wander : widget.look,
            dragging: widget.dragging,
            blinkAt: () => blinkAt,
            hopAt: () => hopAt,
          ),
        ),
      ),
    );
  }
}

class _BotPainter extends CustomPainter {
  final ValueNotifier<double> clock;
  final BotMood mood;
  final Offset look;
  final bool dragging;
  final double Function() blinkAt;
  final double Function() hopAt;
  _BotPainter({required this.clock, required this.mood, required this.look, required this.dragging, required this.blinkAt, required this.hopAt}) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final u = size.width / 100; // work in a 100 x 100 box
    canvas.save();
    canvas.scale(u);

    // float, hop, tilt
    final hopP = ((t - hopAt()) / 0.7).clamp(0.0, 1.0);
    final hop = hopP >= 1 ? 0.0 : math.sin(hopP * math.pi) * 12;
    final bob = math.sin(t * 2.1) * 2.2 * (mood == BotMood.sleepy ? 0.4 : 1) + (dragging ? -4 : 0);
    final dy = bob - hop;
    final tilt = (look.dx * 0.06) + math.sin(t * 1.3) * 0.015 + (mood == BotMood.worried ? -0.05 : 0) + (dragging ? math.sin(t * 14) * 0.05 : 0);

    // soft shadow on the ground
    final sh = 1 - ((dy.abs()) / 22).clamp(0.0, 0.6);
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 95), width: 46 * sh, height: 6 * sh), Paint()..color = const Color(0x33000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5));

    canvas.translate(50, 52 + dy);
    canvas.rotate(tilt);
    canvas.translate(-50, -52);

    final shell = C.navy;
    final rim = Color.lerp(C.teal, Colors.white, 0.25)!;
    const screen = Color(0xFF0B1514);
    final glow = C.limeBright;

    // little body
    final body = RRect.fromRectAndRadius(const Rect.fromLTWH(36, 74, 28, 20), const Radius.circular(12));
    canvas.drawRRect(body, Paint()..color = Color.lerp(shell, Colors.black, 0.25)!);
    // hands
    final wave = mood == BotMood.happy ? math.sin(t * 10) * 5 : 0.0;
    for (final side in [-1.0, 1.0]) {
      final hx = 50 + side * 18;
      final hy = (mood == BotMood.happy ? 76 - 6 + (side > 0 ? wave : -wave) : 82.0);
      canvas.drawCircle(Offset(hx, hy), 5.2, Paint()..color = Color.lerp(shell, Colors.black, 0.2)!);
    }
    // feet
    for (final side in [-1.0, 1.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(50 + side * 8, 93), width: 12, height: 6), const Radius.circular(3)), Paint()..color = Color.lerp(shell, Colors.black, 0.4)!);
    }

    // cactus sprout on top
    final sway = math.sin(t * 2.4) * 1.5 + look.dx * 1.5;
    final sp = Paint()..color = C.limeBright;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(50 + sway * 0.4, 11), width: 6, height: 14), const Radius.circular(3)), sp);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(44 + sway * 0.4, 12), width: 4.5, height: 7), const Radius.circular(2.2)), sp);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(56.5 + sway * 0.4, 9.5), width: 4.5, height: 7), const Radius.circular(2.2)), sp);

    // ear pods
    for (final side in [-1.0, 1.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(50 + side * 40, 48), width: 7, height: 20), const Radius.circular(4)), Paint()..color = rim);
    }

    // head
    final head = RRect.fromRectAndRadius(const Rect.fromLTWH(10, 18, 80, 60), const Radius.circular(24));
    canvas.drawRRect(head, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(shell, Colors.white, 0.28)!, shell]).createShader(head.outerRect));
    canvas.drawRRect(head.deflate(0.8), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = rim.withOpacity(0.7));
    // soft highlight
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(16, 21, 40, 6), const Radius.circular(3)), Paint()..color = Colors.white.withOpacity(0.16));

    // screen
    final scr = RRect.fromRectAndRadius(const Rect.fromLTWH(18, 26, 64, 44), const Radius.circular(17));
    canvas.drawRRect(scr, Paint()..color = screen);
    canvas.save();
    canvas.clipRRect(scr);
    // faint scan lines
    final lp = Paint()..color = Colors.white.withOpacity(0.03)..strokeWidth = 0.6;
    for (double y = 28; y < 70; y += 3) {
      canvas.drawLine(Offset(18, y), Offset(82, y), lp);
    }
    _face(canvas, t, glow);
    canvas.restore();

    canvas.restore();
  }

  void _face(Canvas canvas, double t, Color glow) {
    final lookX = look.dx * 3.2, lookY = look.dy * 2.2;
    final blinkP = ((t - blinkAt()) / 0.18).clamp(0.0, 1.0);
    final blink = blinkP >= 1 ? 1.0 : (1 - math.sin(blinkP * math.pi)).clamp(0.08, 1.0);
    final fill = Paint()..color = glow;
    final stroke = Paint()
      ..color = glow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    final halo = Paint()..color = glow.withOpacity(0.28)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final exL = 36 + lookX, exR = 64 + lookX, ey = 44 + lookY;

    void eye(double cx, double h, double w) {
      final r = Rect.fromCenter(center: Offset(cx, ey), width: w, height: h);
      canvas.drawOval(r.inflate(2), halo);
      canvas.drawOval(r, fill);
    }

    switch (mood) {
      case BotMood.happy:
        for (final cx in [exL, exR]) {
          final p = Path()..moveTo(cx - 6, ey + 3)..quadraticBezierTo(cx, ey - 7, cx + 6, ey + 3);
          canvas.drawPath(p, stroke);
        }
        final m = Path()..moveTo(41 + lookX * 0.5, 55)..quadraticBezierTo(50 + lookX * 0.5, 68, 59 + lookX * 0.5, 55)..close();
        canvas.drawPath(m, fill);
        break;
      case BotMood.worried:
        eye(exL, 11 * blink, 11);
        eye(exR, 11 * blink, 11);
        canvas.drawLine(Offset(exL - 6, ey - 9), Offset(exL + 5, ey - 12), stroke..strokeWidth = 2.6);
        canvas.drawLine(Offset(exR + 6, ey - 9), Offset(exR - 5, ey - 12), stroke);
        final m = Path()..moveTo(43, 62)..quadraticBezierTo(50, 56, 57, 62);
        canvas.drawPath(m, stroke..strokeWidth = 3);
        // sweat drop
        final dropY = 36 + (t * 14 % 12);
        canvas.drawOval(Rect.fromCenter(center: Offset(75, dropY), width: 3.4, height: 5), Paint()..color = const Color(0xFF9BE3F2));
        break;
      case BotMood.focused:
        final r1 = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(exL, ey), width: 13, height: 6 * blink + 1), const Radius.circular(3));
        final r2 = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(exR, ey), width: 13, height: 6 * blink + 1), const Radius.circular(3));
        canvas.drawRRect(r1, fill);
        canvas.drawRRect(r2, fill);
        // working dots
        for (int i = 0; i < 3; i++) {
          final a = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 5 - i * 1.1));
          canvas.drawCircle(Offset(44 + i * 6.0, 59), 1.8, Paint()..color = glow.withOpacity(a));
        }
        break;
      case BotMood.sleepy:
        for (final cx in [exL, exR]) {
          canvas.drawLine(Offset(cx - 6, ey + 1), Offset(cx + 6, ey + 1), stroke);
        }
        final z = (t * 0.8) % 1;
        final tp = TextPainter(
          text: TextSpan(text: 'z', style: TextStyle(color: glow.withOpacity(1 - z), fontSize: 8 + z * 5, fontWeight: FontWeight.w800)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(66 + z * 7, 38 - z * 9));
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 59), width: 5, height: 3 + math.sin(t * 2) * 1), fill);
        break;
      case BotMood.surprised:
        eye(exL, 15, 15);
        eye(exR, 15, 15);
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 60), width: 7, height: 8), fill);
        break;
      case BotMood.idle:
        eye(exL, 14 * blink, 12);
        eye(exR, 14 * blink, 12);
        final m = Path()..moveTo(43 + lookX * 0.4, 56)..quadraticBezierTo(50 + lookX * 0.4, 62, 57 + lookX * 0.4, 56);
        canvas.drawPath(m, stroke..strokeWidth = 3);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _BotPainter o) => o.mood != mood || o.look != look || o.dragging != dragging;
}
