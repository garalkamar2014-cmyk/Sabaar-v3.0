import 'dart:math' as math;
import 'led_text.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'bot_frames.dart';
import 'theme.dart';

enum BotMood { idle, happy, worried, focused, sleepy, surprised, listening, love, dizzy, sparkle, joy, sad, angry, confused, money, shy, thinking }

enum BotAction { none, dance, celebrate, spin, yawn, giggle, wave, wink, nod, shake, think }

/// Lets other widgets make the bot do something ("play it once").
class BotController {
  BotAction? _pending;
  void play(BotAction a) => _pending = a;
  BotAction? take() {
    final a = _pending;
    _pending = null;
    return a;
  }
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

  String? screen; // last screen the person opened
  int screenSeq = 0;
  void screenEvent(String name) {
    screen = name;
    screenSeq++;
    notifyListeners();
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

/// The pre-rendered 3D views of the assistant.
class BotAssets {
  static final Map<String, ui.Image> images = {};
  static Future<void>? _loading;
  static Future<void> load() => _loading ??= _doLoad();

  static Future<void> _doLoad() async {
    for (final f in kBotFrames) {
      try {
        final data = await rootBundle.load(f.asset);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        images[f.asset] = (await codec.getNextFrame()).image;
      } catch (_) {}
    }
  }

  static BotFrame? pick(double yawDeg, bool up) {
    var y = yawDeg % 360;
    if (y > 180) y -= 360;
    BotFrame? best;
    var bd = 999.0;
    for (final f in kBotFrames) {
      if (f.pose != (up ? 1 : 0)) continue;
      var d = (f.angle - y).abs();
      if (d > 180) d = 360 - d;
      if (d < bd) {
        bd = d;
        best = f;
      }
    }
    if (up && bd > 25) return pick(yawDeg, false);
    return best;
  }
}

double _dur(BotAction a) => switch (a) {
      BotAction.dance => 3.4,
      BotAction.celebrate => 2.4,
      BotAction.spin => 1.1,
      BotAction.yawn => 2.2,
      BotAction.giggle => 0.9,
      BotAction.wave => 2.4,
      BotAction.wink => 1.2,
      BotAction.nod => 1.0,
      BotAction.shake => 1.3,
      BotAction.think => 2.6,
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
  final String? Function()? timerOf; // running timer text, shown on the screen
  final bool calm; // no random hops, only slow small eye drifts
  final LedText? led; // a message scrolling over the face
  final DateTime? ledStart;
  const BotHead({super.key, this.led, this.ledStart, this.calm = false, this.timerOf, required this.size, this.mood = BotMood.idle, this.look = Offset.zero, this.dragging = false, this.walking = false, this.halo = false, this.controller, this.talkOf});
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
  Offset cur = Offset.zero; // eased look direction
  double lastS = 0;
  bool pendingBlink = false;

  @override
  void initState() {
    super.initState();
    BotAssets.load().then((_) {
      if (mounted) setState(() {});
    });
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
        if (!pendingBlink && rnd.nextDouble() < 0.25) {
          pendingBlink = true; // a quick second blink
          nextBlink = s + 0.3;
        } else {
          pendingBlink = false;
          nextBlink = s + 2.5 + rnd.nextDouble() * 3;
        }
      }
      if (s > nextLook) {
        final a = widget.calm ? 0.6 : 1.6;
        wander = Offset((rnd.nextDouble() - 0.5) * a, (rnd.nextDouble() - 0.5) * a * 0.55);
        nextLook = s + (widget.calm ? 3.0 + rnd.nextDouble() * 4 : 0.6 + rnd.nextDouble() * 2.8);
      }
      // the eyes and head follow smoothly, with a little overshoot-free ease
      final dt = (s - lastS).clamp(0.0, 0.1).toDouble();
      lastS = s;
      final goal = widget.look == Offset.zero ? wander : widget.look;
      final k = 1 - math.exp(-dt * (widget.look == Offset.zero ? 6.0 : 11.0));
      cur = cur + (goal - cur) * k;
      if (!widget.calm && s > nextHop) {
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
            timerOf: w.timerOf,
            led: w.led,
            ledStart: w.ledStart,
            state: this,
          ),
        ),
      ),
    );
  }
}

/// One jump: crouch (0-0.16), stretch in the air, squash and settle on landing. p goes 0..1.
(double, double) _jump(double p, double h) {
  if (p <= 0 || p >= 1) return (0.0, 1.0);
  if (p < 0.16) return (0.0, 1 - 0.14 * math.sin(p / 0.16 * math.pi / 2));
  if (p < 0.6) {
    final k = (p - 0.16) / 0.44;
    return (h * math.sin(k * math.pi), 1 + 0.1 * math.cos(k * math.pi));
  }
  final k = (p - 0.6) / 0.4;
  return (0.0, 1 - 0.13 * math.exp(-4 * k) * math.cos(k * math.pi * 3));
}

double _pr(int i, [int k = 0]) => ((math.sin(i * 127.1 + k * 311.7) * 43758.5453).abs()) % 1;

class _BotPainter extends CustomPainter {
  final ValueNotifier<double> clock;
  final BotMood mood;
  final Offset look;
  final bool dragging, walking, halo;
  final double Function()? talkOf;
  final String? Function()? timerOf;
  final _BotHeadState state;
  final LedText? led;
  final DateTime? ledStart;
  _BotPainter({this.led, this.ledStart, required this.clock, required this.mood, required this.look, required this.dragging, required this.walking, required this.halo, required this.talkOf, required this.timerOf, required this.state}) : super(repaint: clock);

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
    final lk = Offset(state.cur.dx.clamp(-1.0, 1.0).toDouble(), state.cur.dy.clamp(-1.0, 1.0).toDouble());

    // glow behind (used on the dark assistant page)
    if (halo) {
      canvas.drawCircle(const Offset(50, 52), 52, Paint()..shader = RadialGradient(colors: [glow.withOpacity(0.28), glow.withOpacity(0)]).createShader(Rect.fromCircle(center: const Offset(50, 52), radius: 52)));
    }

    // movement: jumps with a crouch before, a stretch in the air and a squash on landing
    var lift = 0.0, sqY = 1.0;
    final hopP = ((t - state._hopAtSafe) / 0.9);
    if (hopP > 0 && hopP < 1) {
      final j = _jump(hopP, 11);
      lift = j.$1;
      sqY = j.$2;
    }
    if (act == BotAction.celebrate) {
      final j = _jump((ap * 3) % 1, 16);
      lift = j.$1;
      sqY = j.$2;
    } else if (act == BotAction.giggle) {
      final j = _jump((ap * 2) % 1, 6);
      lift = j.$1;
      sqY = j.$2;
    } else if (act == BotAction.dance) {
      lift = math.sin(ap * math.pi * 10).abs() * 6;
      sqY = 1 + 0.045 * math.cos(ap * math.pi * 20);
    } else if (act == BotAction.wave) {
      lift = math.sin(ap * math.pi * 6).abs() * 1.6;
    } else if (act == BotAction.nod) {
      lift = -math.sin(ap * math.pi * 4).abs() * 2.6;
      sqY = 1 - 0.03 * math.sin(ap * math.pi * 4).abs();
    }
    if (walking) {
      lift += math.sin(t * 14).abs() * 3.5;
      sqY *= 1 + 0.03 * math.sin(t * 28);
    }
    final calm = mood == BotMood.sleepy ? 0.4 : 1.0;
    sqY *= 1 + 0.014 * calm * math.sin(t * 2.4); // breathing
    final sqX = 1 / math.sqrt(sqY);
    final bob = math.sin(t * 2.1) * 1.6 * calm + (dragging ? -4 : 0);
    final dy = bob - lift;
    var tilt = lk.dx * 0.05 + math.sin(t * 1.3) * 0.015 + (mood == BotMood.worried ? -0.05 : 0) + (dragging ? math.sin(t * 14) * 0.06 : 0);
    if (act == BotAction.dance) tilt += math.sin(ap * math.pi * 10) * 0.14;
    if (act == BotAction.giggle) tilt += math.sin(ap * math.pi * 12) * 0.06;
    if (act == BotAction.wave) tilt += math.sin(ap * math.pi * 10) * 0.05;
    if (act == BotAction.think) tilt += -0.07 * math.sin(ap * math.pi);
    if (walking) tilt += math.sin(t * 7) * 0.07;
    if (mood == BotMood.dizzy) tilt += math.sin(t * 6) * 0.12;

    // ground shadow
    final sh = (1 - (dy.abs() / 24)).clamp(0.4, 1.0).toDouble();
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 96), width: 50 * sh, height: 7 * sh), Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    canvas.save();
    canvas.translate(50, 96);
    canvas.scale(sqX, sqY);
    canvas.translate(-50, -96);
    canvas.translate(50, 56 + dy);
    canvas.rotate(tilt);
    canvas.translate(-50, -56);

    // ---- the 3D model (pre-rendered views, picked by the way the head is turned) ----
    var yawDeg = lk.dx * 34;
    if (act == BotAction.spin) yawDeg = ap * 360;
    if (act == BotAction.shake) yawDeg = math.sin(ap * math.pi * 4) * 32 * (1 - ap * 0.3);
    if (act == BotAction.think) yawDeg = -24 * math.sin(ap * math.pi).clamp(0.0, 1.0);
    final armsUp = act == BotAction.celebrate || act == BotAction.dance || act == BotAction.wave || mood == BotMood.happy;
    final fr = BotAssets.pick(yawDeg, armsUp);
    final img = fr == null ? null : BotAssets.images[fr.asset];
    if (fr != null && img != null) {
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), const Rect.fromLTWH(0, 0, 100, 100), Paint()..filterQuality = FilterQuality.medium);
      final fade = ((fr.vis - 0.14) / 0.4).clamp(0.0, 1.0).toDouble();
      if (fade > 0.01) {
        final h = fr.h;
        final m = Float64List.fromList([h[0], h[3], 0, h[6], h[1], h[4], 0, h[7], 0, 0, 1, 0, h[2], h[5], 0, h[8]]);
        canvas.save();
        canvas.transform(m);
        canvas.clipRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(20, 28, 60, 40), const Radius.circular(16)));
        if (fade < 1) canvas.saveLayer(null, Paint()..color = Colors.white.withOpacity(fade));
        final lp = Paint()..color = Colors.white.withOpacity(0.03)..strokeWidth = 0.6;
        for (double y = 27; y < 70; y += 2.6) {
          canvas.drawLine(Offset(18, y), Offset(82, y), lp);
        }
        _face(canvas, t, glow, lk, act, ap);
        if (fade < 1) canvas.restore();
        canvas.restore();
      }
      if (mood == BotMood.listening) {
        for (final side in [-1.0, 1.0]) {
          for (int k = 0; k < 2; k++) {
            final ph = ((t * 1.4 + k * 0.5) % 1);
            canvas.drawArc(Rect.fromCenter(center: Offset(50 + side * 42, 47), width: 12 + ph * 16, height: 18 + ph * 16), side < 0 ? math.pi * 0.62 : -math.pi * 0.38, math.pi * 0.76, false,
                Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..strokeCap = StrokeCap.round..color = glow.withOpacity((1 - ph) * 0.7));
          }
        }
      }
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

    if (led != null && ledStart != null) {
      final el = DateTime.now().difference(ledStart!).inMilliseconds / 1000;
      if (el < led!.seconds) {
        led!.paint(canvas, const Rect.fromLTWH(24, 28, 52, 38), el, glow, alpha: (el / 0.25).clamp(0.0, 1.0).toDouble(), blur: 1.4);
        return;
      }
    }
    if (act == BotAction.wink) {
      eye(exL, 14 * blink, 12);
      canvas.drawPath(Path()..moveTo(exR - 6.5, ey + 3)..quadraticBezierTo(exR, ey - 8, exR + 6.5, ey + 3), stroke..strokeWidth = 3.6);
      canvas.drawPath(Path()..moveTo(41, 55)..quadraticBezierTo(50, 66, 59, 55)..close(), fill);
      cheeks();
      return;
    }
    if (act == BotAction.think) {
      canvas.save();
      canvas.translate(-3, -4);
      eye(exL, 14 * blink, 12);
      eye(exR, 14 * blink, 12);
      canvas.restore();
      canvas.drawLine(const Offset(44, 58), const Offset(54, 57), stroke..strokeWidth = 3);
      for (int i = 0; i < 3; i++) {
        final a = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t * 6 - i * 1.2));
        canvas.drawCircle(Offset(66 + i * 5.0, 33 - i * 2.0), 1.7, Paint()..color = glow.withOpacity(a));
      }
      return;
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
        final tt = timerOf?.call();
        if (tt != null) {
          // the running timer fills the screen in place of the eyes
          final tp = TextPainter(
            text: TextSpan(text: tt, style: TextStyle(color: glow, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFeatures: const [FontFeature.tabularFigures()], shadows: [Shadow(color: glow.withOpacity(0.55), blurRadius: 6)])),
            textDirection: TextDirection.ltr,
          )..layout();
          final fit = tp.width > 54 ? 54 / tp.width : 1.0;
          canvas.save();
          canvas.translate(50 + lookX * 0.4, 49 + lookY * 0.3);
          canvas.scale(fit);
          tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
          canvas.restore();
          break;
        }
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
      case BotMood.sparkle:
        for (final cx in [exL, exR]) {
          final r = 7.5 * (1 + 0.1 * math.sin(t * 6 + cx));
          final p = Path()
            ..moveTo(cx, ey - r)
            ..quadraticBezierTo(cx, ey, cx + r, ey)
            ..quadraticBezierTo(cx, ey, cx, ey + r)
            ..quadraticBezierTo(cx, ey, cx - r, ey)
            ..quadraticBezierTo(cx, ey, cx, ey - r);
          canvas.drawPath(p, halo);
          canvas.drawPath(p, fill);
        }
        canvas.drawPath(Path()..moveTo(41, 55)..quadraticBezierTo(50, 66, 59, 55)..close(), fill);
        break;
      case BotMood.joy:
        for (final sd in [-1.0, 1.0]) {
          final cx = sd < 0 ? exL : exR;
          canvas.drawPath(Path()..moveTo(cx - sd * 5, ey - 5.5)..lineTo(cx + sd * 4, ey)..lineTo(cx - sd * 5, ey + 5.5), stroke..strokeWidth = 3.4);
        }
        canvas.drawPath(Path()..moveTo(41, 55)..quadraticBezierTo(50, 68, 59, 55)..close(), fill);
        cheeks();
        break;
      case BotMood.sad:
        eye(exL, 11, 11);
        eye(exR, 11, 11);
        canvas.drawLine(Offset(exL - 6, ey - 10), Offset(exL + 5, ey - 7), stroke..strokeWidth = 2.6);
        canvas.drawLine(Offset(exR + 6, ey - 10), Offset(exR - 5, ey - 7), stroke);
        canvas.drawPath(Path()..moveTo(43, 62)..quadraticBezierTo(50, 55, 57, 62), stroke..strokeWidth = 3);
        final ty = ey + 8 + ((t * 0.7) % 1) * 12;
        canvas.drawOval(Rect.fromCenter(center: Offset(exR + 2, ty), width: 3.4, height: 5), Paint()..color = const Color(0xFF9BE3F2).withOpacity(1 - ((t * 0.7) % 1)));
        break;
      case BotMood.angry:
        eye(exL, 9, 12);
        eye(exR, 9, 12);
        const red = Color(0xFFFF8A7A);
        final bp = Paint()..color = red..style = PaintingStyle.stroke..strokeWidth = 3.2..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(exL - 7, ey - 9), Offset(exL + 6, ey - 4.5), bp);
        canvas.drawLine(Offset(exR + 7, ey - 9), Offset(exR - 6, ey - 4.5), bp);
        canvas.drawPath(Path()..moveTo(43, 62)..quadraticBezierTo(50, 56, 57, 62), stroke..strokeWidth = 3);
        break;
      case BotMood.confused:
        canvas.drawLine(Offset(exL - 6, ey + 1), Offset(exL + 6, ey - 1.5), stroke..strokeWidth = 3.4);
        canvas.drawLine(Offset(exR - 6, ey - 1.5), Offset(exR + 6, ey + 1), stroke);
        final q = TextPainter(text: TextSpan(text: '?', style: TextStyle(color: glow, fontSize: 13, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
        q.paint(canvas, Offset(70, 26 + 1.5 * math.sin(t * 4)));
        canvas.drawPath(Path()..moveTo(43, 59)..quadraticBezierTo(46.5, 55, 50, 59)..quadraticBezierTo(53.5, 63, 57, 59), stroke..strokeWidth = 2.6);
        break;
      case BotMood.money:
        for (final cx in [exL, exR]) {
          final d = TextPainter(
            text: TextSpan(text: '\$', style: TextStyle(color: const Color(0xFFC5F25A), fontSize: 19 * (1 + 0.08 * math.sin(t * 7)), fontWeight: FontWeight.w900, shadows: [Shadow(color: glow.withOpacity(0.6), blurRadius: 5)])),
            textDirection: TextDirection.ltr,
          )..layout();
          d.paint(canvas, Offset(cx - d.width / 2, ey - d.height / 2));
        }
        canvas.drawPath(Path()..moveTo(41, 55)..quadraticBezierTo(50, 67, 59, 55)..close(), fill);
        break;
      case BotMood.shy:
        for (final cx in [exL, exR]) {
          canvas.drawPath(Path()..moveTo(cx - 6, ey - 1)..quadraticBezierTo(cx, ey + 7, cx + 6, ey - 1), stroke..strokeWidth = 3.2);
        }
        canvas.drawPath(Path()..moveTo(45, 57)..quadraticBezierTo(50, 61, 55, 57), stroke..strokeWidth = 2.8);
        cheeks();
        break;
      case BotMood.thinking:
        canvas.save();
        canvas.translate(-3, -4);
        eye(exL, 14 * blink, 12);
        eye(exR, 14 * blink, 12);
        canvas.restore();
        canvas.drawLine(const Offset(44, 58), const Offset(54, 57), stroke..strokeWidth = 3);
        for (int i = 0; i < 3; i++) {
          final a = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t * 6 - i * 1.2));
          canvas.drawCircle(Offset(66 + i * 5.0, 33 - i * 2.0), 1.7, Paint()..color = glow.withOpacity(a));
        }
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
