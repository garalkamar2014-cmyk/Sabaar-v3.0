import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'theme.dart';

enum BotMood { idle, happy, worried, focused, sleepy, surprised, listening, love, dizzy }

enum BotAction { none, dance, celebrate, spin, yawn, giggle }

/// Lets other widgets make the bot do something ("play it once").
class BotController {
  BotAction? _pending;
  void play(BotAction a) => _pending = a;
}

/// Shared state of the assistant character across the whole app.
class BotBrain extends ChangeNotifier {
  static final BotBrain i = BotBrain();
  bool enabled = false; // the home shell is on screen
  bool aiOpen = false; // the full screen assistant is open (it shows the big bot itself)
  Offset pointer = Offset.zero; // last touch, global
  bool hasPointer = false;
  DateTime lastTouch = DateTime.now();
  void touch(Offset p) {
    pointer = p;
    hasPointer = true;
    lastTouch = DateTime.now();
  }

  void setEnabled(bool v) {
    if (enabled == v) return;
    enabled = v;
    notifyListeners();
  }

  void setAiOpen(bool v) {
    if (aiOpen == v) return;
    aiOpen = v;
    notifyListeners();
  }
}

double _dur(BotAction a) => switch (a) {
      BotAction.dance => 3.4,
      BotAction.celebrate => 2.4,
      BotAction.spin => 1.1,
      BotAction.yawn => 2.2,
      BotAction.giggle => 0.9,
      BotAction.none => 1,
    };

/// Sabaar's assistant: a soft 3D plastic robot head with a glowing screen face and a cactus sprout.
/// It blinks, looks at your finger, bobs, hops, dances, and its face follows what is going on.
class BotHead extends StatefulWidget {
  final double size;
  final BotMood mood;
  final Offset look; // -1..1 where the eyes look (zero = wander on its own)
  final bool dragging;
  final bool walking;
  final bool halo;
  final BotController? controller;
  final double Function()? talkOf; // mouth movement 0..1
  const BotHead({super.key, required this.size, this.mood = BotMood.idle, this.look = Offset.zero, this.dragging = false, this.walking = false, this.halo = false, this.controller, this.talkOf});
  @override
  State<BotHead> createState() => _BotHeadState();
}

class _BotHeadState extends State<BotHead> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  final ValueNotifier<double> t = ValueNotifier(0);
  final rnd = math.Random();
  double nextBlink = 2.5, blinkAt = -9, nextLook = 1.5, nextHop = 8, hopAt = -9, actionAt = -99;
  BotAction action = BotAction.none;
  Offset wander = Offset.zero;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((el) {
      final s = el.inMicroseconds / 1e6;
      final c = widget.controller;
      if (c != null && c._pending != null) {
        action = c._pending!;
        c._pending = null;
        actionAt = s;
      }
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
    final w = widget;
    return SizedBox(
      width: w.size,
      height: w.size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _BotPainter(
            clock: t,
            mood: w.mood,
            look: w.look == Offset.zero ? wander : w.look,
            dragging: w.dragging,
            walking: w.walking,
            halo: w.halo,
            talkOf: w.talkOf,
            state: this,
          ),
        ),
      ),
    );
  }
}

double _pr(int i, [int k = 0]) => ((math.sin(i * 127.1 + k * 311.7) * 43758.5453).abs()) % 1;

class _BotPainter extends CustomPainter {
  final ValueNotifier<double> clock;
  final BotMood mood;
  final Offset look;
  final bool dragging, walking, halo;
  final double Function()? talkOf;
  final _BotHeadState state;
  _BotPainter({required this.clock, required this.mood, required this.look, required this.dragging, required this.walking, required this.halo, required this.talkOf, required this.state}) : super(repaint: clock);

  Color _lt(Color c, double a) => Color.lerp(c, Colors.white, a)!;
  Color _dk(Color c, double a) => Color.lerp(c, Colors.black, a)!;

  Paint _sphere(Offset c, double r, Color base) => Paint()
    ..shader = RadialGradient(center: const Alignment(-0.4, -0.5), radius: 1.0, colors: [_lt(base, 0.4), base, _dk(base, 0.4)], stops: const [0, 0.5, 1]).createShader(Rect.fromCircle(center: c, radius: r));

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final u = size.width / 100;
    canvas.scale(u);

    var act = BotAction.none;
    var ap = 0.0;
    if (state.action != BotAction.none) {
      final p = (t - state.actionAt) / _dur(state.action);
      if (p >= 0 && p < 1) {
        act = state.action;
        ap = p;
      }
    }

    final shell = C.navy;
    final rim = _lt(C.teal, 0.3);
    final glow = C.limeBright;
    final lk = Offset(look.dx.clamp(-1.0, 1.0).toDouble(), look.dy.clamp(-1.0, 1.0).toDouble());

    // glow behind (used on the dark assistant page)
    if (halo) {
      canvas.drawCircle(const Offset(50, 52), 52, Paint()..shader = RadialGradient(colors: [glow.withOpacity(0.28), glow.withOpacity(0)]).createShader(Rect.fromCircle(center: const Offset(50, 52), radius: 52)));
    }

    // movement
    final hopP = ((t - state._hopAtSafe) / 0.7).clamp(0.0, 1.0);
    var hop = hopP >= 1 ? 0.0 : math.sin(hopP * math.pi) * 11;
    if (act == BotAction.celebrate) hop += math.sin(ap * math.pi * 4).abs() * 15 * (1 - ap * 0.4);
    if (act == BotAction.dance) hop += math.sin(ap * math.pi * 10).abs() * 6;
    if (act == BotAction.giggle) hop += math.sin(ap * math.pi * 4).abs() * 4;
    if (walking) hop += math.sin(t * 14).abs() * 4;
    final calm = mood == BotMood.sleepy ? 0.4 : 1.0;
    final bob = math.sin(t * 2.1) * 2.2 * calm + (dragging ? -4 : 0);
    final dy = bob - hop;
    var tilt = lk.dx * 0.05 + math.sin(t * 1.3) * 0.015 + (mood == BotMood.worried ? -0.05 : 0) + (dragging ? math.sin(t * 14) * 0.06 : 0);
    if (act == BotAction.dance) tilt += math.sin(ap * math.pi * 10) * 0.14;
    if (act == BotAction.giggle) tilt += math.sin(ap * math.pi * 12) * 0.06;
    if (walking) tilt += math.sin(t * 7) * 0.07;
    if (mood == BotMood.dizzy) tilt += math.sin(t * 6) * 0.12;
    var spinCos = 1.0;
    if (act == BotAction.spin) spinCos = math.cos(ap * math.pi * 2);
    final back = spinCos < 0;
    final sx = spinCos.abs().clamp(0.06, 1.0).toDouble();

    // ground shadow
    final sh = (1 - (dy.abs() / 24)).clamp(0.4, 1.0).toDouble();
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 96), width: 50 * sh, height: 7 * sh), Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    canvas.save();
    canvas.translate(50, 56 + dy);
    canvas.rotate(tilt);
    canvas.scale(sx, 1 + (1 - sx) * 0.02);
    canvas.translate(-50, -56);

    final yaw = lk.dx;
    final yx = yaw * 3.0;

    // ---- body ----
    final bodyR = RRect.fromRectAndRadius(const Rect.fromLTWH(35, 72, 30, 23), const Radius.circular(13));
    canvas.drawRRect(bodyR, Paint()..shader = RadialGradient(center: const Alignment(-0.5, -0.7), radius: 1.2, colors: [_lt(shell, 0.2), _dk(shell, 0.15), _dk(shell, 0.5)], stops: const [0, 0.55, 1]).createShader(bodyR.outerRect));
    // tiny screen on the belly: a lime dot that pulses
    canvas.drawCircle(const Offset(50, 85), 2.4, Paint()..color = glow.withOpacity(0.55 + 0.35 * math.sin(t * 3)));
    // feet
    final stepL = walking ? math.max(0.0, math.sin(t * 14)) * 3 : 0.0;
    final stepR = walking ? math.max(0.0, -math.sin(t * 14)) * 3 : 0.0;
    for (final side in [-1.0, 1.0]) {
      final r = Rect.fromCenter(center: Offset(50 + side * 8.5, 94.5 - (side < 0 ? stepL : stepR)), width: 13, height: 7);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3.6)), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_dk(shell, 0.15), _dk(shell, 0.55)]).createShader(r));
    }
    // arms and hands
    final armsUp = act == BotAction.celebrate || act == BotAction.dance || mood == BotMood.happy;
    for (final side in [-1.0, 1.0]) {
      final wave = armsUp ? math.sin(t * (act == BotAction.dance ? 12 : 9) + (side > 0 ? 0 : 2)) * 5 : 0.0;
      final sh0 = Offset(50 + side * 14, 78);
      final hand = armsUp ? Offset(50 + side * 24, 62 + wave) : Offset(50 + side * 21 + (walking ? math.sin(t * 14) * side * 2 : 0), 84);
      canvas.drawLine(sh0, hand, Paint()..color = _dk(shell, 0.28)..strokeWidth = 6.4..strokeCap = StrokeCap.round);
      canvas.drawCircle(hand, 4.6, _sphere(hand, 4.6, _dk(shell, 0.05)));
    }

    // ---- ear pods ----
    for (final side in [-1.0, 1.0]) {
      final near = side * yaw; // positive when this ear turns toward us
      final wEar = 7.0 * (1 + near * 0.35);
      final cx = 50 + side * 40.5 + yx * 0.4;
      final r = Rect.fromCenter(center: Offset(cx, 48), width: wEar, height: 20);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..shader = LinearGradient(colors: [_lt(rim, 0.35), rim, _dk(rim, 0.45)]).createShader(r));
      if (mood == BotMood.listening) {
        for (int k = 0; k < 2; k++) {
          final ph = ((t * 1.4 + k * 0.5) % 1);
          canvas.drawArc(Rect.fromCenter(center: Offset(cx, 48), width: 12 + ph * 16, height: 18 + ph * 16), side < 0 ? math.pi * 0.62 : -math.pi * 0.38, math.pi * 0.76, false,
              Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..strokeCap = StrokeCap.round..color = glow.withOpacity((1 - ph) * 0.7));
        }
      }
    }

    // ---- cactus sprout ----
    final sway = math.sin(t * 2.4) * 1.6 + lk.dx * 1.6 + (act == BotAction.dance ? math.sin(ap * math.pi * 10) * 3 : 0);
    final sx0 = 50 + yx * 0.5;
    Paint cactus(Rect r) => Paint()..shader = LinearGradient(colors: [_lt(glow, 0.35), glow, _dk(glow, 0.3)]).createShader(r);
    final trunk = Rect.fromCenter(center: Offset(sx0 + sway * 0.4, 12.5), width: 7, height: 16);
    final armL = Rect.fromCenter(center: Offset(sx0 - 6 + sway * 0.4, 13), width: 5, height: 8);
    final armR = Rect.fromCenter(center: Offset(sx0 + 6.6 + sway * 0.4, 10), width: 5, height: 8);
    canvas.drawRRect(RRect.fromRectAndRadius(armL, const Radius.circular(2.5)), cactus(armL));
    canvas.drawRRect(RRect.fromRectAndRadius(armR, const Radius.circular(2.5)), cactus(armR));
    canvas.drawRRect(RRect.fromRectAndRadius(trunk, const Radius.circular(3.5)), cactus(trunk));
    canvas.drawCircle(Offset(sx0 + sway * 0.5 + 1, 3.2), 2.1, Paint()..color = const Color(0xFFFF8FA3)); // little flower
    canvas.drawCircle(Offset(sx0 + sway * 0.5 + 1, 3.2), 0.8, Paint()..color = const Color(0xFFFFE08A));

    // ---- head ----
    final hx = yx * 0.35;
    final headRect = Rect.fromLTWH(10 + hx, 18, 80, 60);
    final head = RRect.fromRectAndRadius(headRect, const Radius.circular(25));
    // drop shadow on body
    canvas.drawRRect(head.shift(const Offset(0, 3.5)), Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2));
    canvas.drawRRect(head, Paint()..shader = RadialGradient(center: const Alignment(-0.55, -0.8), radius: 1.45, colors: [_lt(shell, 0.5), _lt(shell, 0.14), shell, _dk(shell, 0.4)], stops: const [0, 0.3, 0.68, 1]).createShader(headRect));
    canvas.save();
    canvas.clipRRect(head);
    // bottom core shadow + right rim light
    canvas.drawRect(headRect, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black.withOpacity(0.28)], stops: const [0.55, 1]).createShader(headRect));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(86 + hx, 26, 3.5, 44), const Radius.circular(2)), Paint()..color = rim.withOpacity(0.55)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4));
    // glossy highlight
    canvas.save();
    canvas.translate(31 + hx, 24);
    canvas.rotate(-0.16);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 34, height: 6.4), Paint()..color = Colors.white.withOpacity(0.38)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6));
    canvas.restore();
    canvas.drawCircle(Offset(76 + hx, 26), 1.7, Paint()..color = Colors.white.withOpacity(0.42));
    canvas.restore();
    canvas.drawRRect(head.deflate(0.7), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withOpacity(0.55), rim.withOpacity(0.15), Colors.black.withOpacity(0.3)]).createShader(headRect));

    if (back) {
      // back of the head while spinning
      canvas.drawCircle(Offset(50 + hx, 48), 9, _sphere(Offset(50 + hx, 48), 9, rim));
      canvas.drawCircle(Offset(50 + hx, 48), 3, Paint()..color = glow.withOpacity(0.8));
    } else {
      // bezel (inset look)
      final bez = RRect.fromRectAndRadius(Rect.fromLTWH(15.5 + hx + yx * 0.4, 23.5, 69, 49), const Radius.circular(20));
      canvas.drawRRect(bez, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_dk(shell, 0.55), _lt(shell, 0.28)]).createShader(bez.outerRect));
      final scr = RRect.fromRectAndRadius(Rect.fromLTWH(18 + hx + yx * 0.9, 26, 64, 44), const Radius.circular(17));
      canvas.drawRRect(scr, Paint()..shader = RadialGradient(center: const Alignment(0, -0.2), radius: 1.0, colors: const [Color(0xFF133331), Color(0xFF071010), Color(0xFF030606)], stops: const [0, 0.7, 1]).createShader(scr.outerRect));
      canvas.save();
      canvas.clipRRect(scr);
      final lp = Paint()..color = Colors.white.withOpacity(0.028)..strokeWidth = 0.6;
      for (double y = 27; y < 70; y += 2.6) {
        canvas.drawLine(Offset(18 + hx, y), Offset(84 + hx, y), lp);
      }
      canvas.translate(hx + yx * 0.9 + yx * 0.8, 0);
      _face(canvas, t, glow, lk, act, ap);
      canvas.translate(-(hx + yx * 0.9 + yx * 0.8), 0);
      // glass reflection
      final refl = Path()..moveTo(18 + hx + yx * 0.9, 26)..lineTo(58 + hx + yx * 0.9, 26)..lineTo(30 + hx + yx * 0.9, 70)..lineTo(18 + hx + yx * 0.9, 70)..close();
      canvas.drawPath(refl, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withOpacity(0.1), Colors.white.withOpacity(0)]).createShader(scr.outerRect));
      canvas.restore();
    }
    canvas.restore();

    // ---- effects drawn in the upright frame ----
    _effects(canvas, t, glow, act, ap);
  }

  void _face(Canvas canvas, double t, Color glow, Offset lk, BotAction act, double ap) {
    final lookX = lk.dx * 3.4, lookY = lk.dy * 2.4;
    final blinkP = ((t - state._blinkAtSafe) / 0.18).clamp(0.0, 1.0);
    final blink = blinkP >= 1 ? 1.0 : (1 - math.sin(blinkP * math.pi)).clamp(0.08, 1.0).toDouble();
    final fill = Paint()..color = glow;
    final stroke = Paint()..color = glow..style = PaintingStyle.stroke..strokeWidth = 3.6..strokeCap = StrokeCap.round;
    final halo = Paint()..color = glow.withOpacity(0.3)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
    final exL = 36 + lookX, exR = 64 + lookX, ey = 44 + lookY;
    final talk = (talkOf?.call() ?? 0).clamp(0.0, 1.0).toDouble();

    void eye(double cx, double h, double w) {
      final r = Rect.fromCenter(center: Offset(cx, ey), width: w, height: h);
      canvas.drawOval(r.inflate(2.2), halo);
      canvas.drawOval(r, Paint()..shader = RadialGradient(center: const Alignment(-0.2, -0.3), colors: [_lt(glow, 0.55), glow, _dk(glow, 0.12)], stops: const [0, 0.45, 1]).createShader(r));
      canvas.drawOval(Rect.fromCenter(center: Offset(cx - w * 0.16, ey - h * 0.22), width: w * 0.24, height: math.max(0.5, h * 0.2)), Paint()..color = Colors.white.withOpacity(0.7));
    }

    Path heart(Offset c, double s) {
      final p = Path()..moveTo(c.dx, c.dy + s * 0.9);
      p.cubicTo(c.dx - s * 1.5, c.dy - s * 0.1, c.dx - s * 0.9, c.dy - s * 1.1, c.dx, c.dy - s * 0.35);
      p.cubicTo(c.dx + s * 0.9, c.dy - s * 1.1, c.dx + s * 1.5, c.dy - s * 0.1, c.dx, c.dy + s * 0.9);
      return p;
    }

    void cheeks() {
      final cp = Paint()..color = const Color(0xFFFF8FA3).withOpacity(0.38)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
      canvas.drawOval(Rect.fromCenter(center: Offset(27 + lookX * 0.4, 56), width: 8, height: 4.5), cp);
      canvas.drawOval(Rect.fromCenter(center: Offset(73 + lookX * 0.4, 56), width: 8, height: 4.5), cp);
    }

    if (act == BotAction.yawn) {
      final k = math.sin(ap * math.pi);
      for (final cx in [exL, exR]) {
        canvas.drawArc(Rect.fromCenter(center: Offset(cx, ey + 1), width: 12, height: 7), 0.2, math.pi - 0.4, false, stroke..strokeWidth = 3);
      }
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 60), width: 8 + 6 * k, height: 3 + 11 * k), fill);
      return;
    }

    switch (mood) {
      case BotMood.happy:
        for (final cx in [exL, exR]) {
          final p = Path()..moveTo(cx - 6.5, ey + 3)..quadraticBezierTo(cx, ey - 8, cx + 6.5, ey + 3);
          canvas.drawPath(p, stroke..strokeWidth = 3.6);
        }
        final m = Path()..moveTo(41 + lookX * 0.5, 55)..quadraticBezierTo(50 + lookX * 0.5, 69, 59 + lookX * 0.5, 55)..close();
        canvas.drawPath(m, fill);
        cheeks();
        break;
      case BotMood.love:
        final beat = 1 + 0.12 * math.sin(t * 8);
        canvas.drawPath(heart(Offset(exL, ey), 6.5 * beat), Paint()..color = const Color(0xFFFF6F91));
        canvas.drawPath(heart(Offset(exR, ey), 6.5 * beat), Paint()..color = const Color(0xFFFF6F91));
        final m = Path()..moveTo(43, 56)..quadraticBezierTo(50, 64, 57, 56);
        canvas.drawPath(m, stroke..strokeWidth = 3);
        cheeks();
        break;
      case BotMood.worried:
        eye(exL, 11 * blink, 11);
        eye(exR, 11 * blink, 11);
        canvas.drawLine(Offset(exL - 6, ey - 9), Offset(exL + 5, ey - 12), stroke..strokeWidth = 2.6);
        canvas.drawLine(Offset(exR + 6, ey - 9), Offset(exR - 5, ey - 12), stroke);
        canvas.drawPath(Path()..moveTo(43, 62)..quadraticBezierTo(50, 56, 57, 62), stroke..strokeWidth = 3);
        canvas.drawOval(Rect.fromCenter(center: Offset(75, 34 + (t * 14 % 14)), width: 3.4, height: 5), Paint()..color = const Color(0xFF9BE3F2));
        break;
      case BotMood.focused:
        for (final cx in [exL, exR]) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, ey), width: 13, height: 6 * blink + 1), const Radius.circular(3)), fill);
        }
        if (talk > 0.05) {
          canvas.drawOval(Rect.fromCenter(center: const Offset(50, 59), width: 9, height: 2 + talk * 7), fill);
        } else {
          for (int i = 0; i < 3; i++) {
            final a = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 5 - i * 1.1));
            canvas.drawCircle(Offset(44 + i * 6.0, 59), 1.8, Paint()..color = glow.withOpacity(a));
          }
        }
        break;
      case BotMood.sleepy:
        for (final cx in [exL, exR]) {
          canvas.drawLine(Offset(cx - 6, ey + 1), Offset(cx + 6, ey + 1), stroke..strokeWidth = 3.4);
        }
        final z = (t * 0.8) % 1;
        final tp = TextPainter(text: TextSpan(text: 'z', style: TextStyle(color: glow.withOpacity(1 - z), fontSize: 8 + z * 5, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(66 + z * 7, 38 - z * 9));
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 59), width: 5, height: 3 + math.sin(t * 2)), fill);
        break;
      case BotMood.surprised:
        eye(exL, 15, 15);
        eye(exR, 15, 15);
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 60), width: 7, height: 8), fill);
        break;
      case BotMood.listening:
        final k = 1 + talk * 0.3;
        eye(exL, 15 * blink * k, 13 * k);
        eye(exR, 15 * blink * k, 13 * k);
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 60), width: 5 + talk * 4, height: 3 + talk * 6), fill);
        break;
      case BotMood.dizzy:
        for (final cx in [exL, exR]) {
          final p = Path();
          for (double a = 0; a < 3 * math.pi * 2; a += 0.3) {
            final r = 0.7 + a * 0.28;
            final ang = a + t * 9;
            final pt = Offset(cx + math.cos(ang) * r, ey + math.sin(ang) * r);
            if (a == 0) {
              p.moveTo(pt.dx, pt.dy);
            } else {
              p.lineTo(pt.dx, pt.dy);
            }
          }
          canvas.drawPath(p, stroke..strokeWidth = 1.8);
        }
        canvas.drawPath(Path()..moveTo(42, 60)..quadraticBezierTo(46, 56, 50, 60)..quadraticBezierTo(54, 64, 58, 60), stroke..strokeWidth = 2.6);
        break;
      case BotMood.idle:
        if (act == BotAction.giggle) {
          for (final cx in [exL, exR]) {
            canvas.drawPath(Path()..moveTo(cx - 6.5, ey + 3)..quadraticBezierTo(cx, ey - 8, cx + 6.5, ey + 3), stroke..strokeWidth = 3.6);
          }
          canvas.drawPath(Path()..moveTo(42, 55)..quadraticBezierTo(50, 68, 58, 55)..close(), fill);
          cheeks();
          break;
        }
        eye(exL, 14 * blink, 12);
        eye(exR, 14 * blink, 12);
        if (talk > 0.05) {
          canvas.drawOval(Rect.fromCenter(center: Offset(50 + lookX * 0.4, 59), width: 10, height: 2 + talk * 8), fill);
        } else {
          canvas.drawPath(Path()..moveTo(43 + lookX * 0.4, 56)..quadraticBezierTo(50 + lookX * 0.4, 62, 57 + lookX * 0.4, 56), stroke..strokeWidth = 3);
        }
        break;
    }
  }

  void _effects(Canvas canvas, double t, Color glow, BotAction act, double ap) {
    if (act == BotAction.celebrate) {
      const cols = [Color(0xFFFF8FA3), Color(0xFFFFD166), Color(0xFF7BD9C8), Color(0xFFA0A8FF), Color(0xFFC5F25A)];
      for (int i = 0; i < 22; i++) {
        final vx = (_pr(i) - 0.5) * 120, vy = -30 - _pr(i, 1) * 40;
        final x = 50 + vx * ap, y = 30 + vy * ap + 110 * ap * ap * (0.5 + _pr(i, 2));
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(ap * 9 * (_pr(i, 3) - 0.5) * 2);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 3.4, height: 1.8), Paint()..color = cols[i % cols.length].withOpacity((1 - ap * ap * ap).clamp(0.0, 1.0)));
        canvas.restore();
      }
    }
    if (act == BotAction.dance) {
      for (int i = 0; i < 3; i++) {
        final p = ((ap * 3.4 + i / 3) % 1);
        final tp = TextPainter(text: TextSpan(text: i == 1 ? '♫' : '♪', style: TextStyle(color: glow.withOpacity(1 - p), fontSize: 11 + i * 1.5, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(i.isEven ? 4 + p * 8 : 82 - p * 8, 40 - p * 34 + (i == 1 ? 8 : 0)));
      }
    }
    if (mood == BotMood.dizzy) {
      for (int i = 0; i < 3; i++) {
        final a = t * 5 + i * 2.09;
        canvas.drawCircle(Offset(50 + math.cos(a) * 20, 12 + math.sin(a) * 4), 2.2, Paint()..color = glow);
      }
    }
    if (mood == BotMood.love) {
      for (int i = 0; i < 3; i++) {
        final p = ((t * 0.6 + i / 3) % 1);
        final c = Offset(24 + i * 26 + math.sin(p * 6) * 3, 36 - p * 34);
        final s = 3.0 + i * 0.5;
        final path = Path()..moveTo(c.dx, c.dy + s * 0.9);
        path.cubicTo(c.dx - s * 1.5, c.dy - s * 0.1, c.dx - s * 0.9, c.dy - s * 1.1, c.dx, c.dy - s * 0.35);
        path.cubicTo(c.dx + s * 0.9, c.dy - s * 1.1, c.dx + s * 1.5, c.dy - s * 0.1, c.dx, c.dy + s * 0.9);
        canvas.drawPath(path, Paint()..color = const Color(0xFFFF6F91).withOpacity(1 - p));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BotPainter o) => o.mood != mood || o.look != look || o.dragging != dragging || o.walking != walking;
}

extension on _BotHeadState {
  double get _hopAtSafe => hopAt;
  double get _blinkAtSafe => blinkAt;
}
