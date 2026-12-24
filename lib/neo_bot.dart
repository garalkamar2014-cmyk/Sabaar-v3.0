import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'bot_head.dart';
import 'led_text.dart';

double _ease(double a, double b, double t) => a + (b - a) * t;

/// Neo assistant: just a floating head. A graphite rounded body, a dark screen and two glowing pill eyes.
/// It only hovers in place; expressions are small and slow. [presence] 1 = shown, 0 = gone (a faint glowing dot).
class NeoBotHead extends StatefulWidget {
  final double size;
  final BotMood mood;
  final Offset look;
  final BotController? controller;
  final double Function()? talkOf;
  final String? Function()? timerOf;
  final Animation<double> presence;
  final bool appearing;
  final LedText? led; // a message scrolling over the face
  final DateTime? ledStart;
  const NeoBotHead({super.key, this.led, this.ledStart, required this.size, required this.presence, this.appearing = true, this.mood = BotMood.idle, this.look = Offset.zero, this.controller, this.talkOf, this.timerOf});
  @override
  State<NeoBotHead> createState() => _NeoBotHeadState();
}

class _NeoBotHeadState extends State<NeoBotHead> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  final ValueNotifier<double> clock = ValueNotifier(0);
  final rnd = math.Random();
  double nextBlink = 3, blinkAt = -9, lastS = 0;
  String lastTimer = '';
  double lmix = 0; // 0 = face, 1 = scrolling message
  double tmix = 0; // 0 = eyes, 1 = the running timer fills the face
  double sad = 0, angry = 0, think = 0, gmix = 0;
  BotMood glyph = BotMood.sparkle;
  double open = 1, happy = 0, worry = 0, wide = 1, tall = 1, glow = 1, love = 0, dizzy = 0;
  Offset cur = Offset.zero;
  BotAction action = BotAction.none;
  double actionAt = -99;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((el) {
      final s = el.inMicroseconds / 1e6;
      final dt = (s - lastS).clamp(0.0, 0.1).toDouble();
      lastS = s;
      final a = widget.controller?.take();
      if (a != null && a != BotAction.none) {
        action = a;
        actionAt = s;
      }
      if (s > nextBlink) {
        blinkAt = s;
        nextBlink = s + 3.5 + rnd.nextDouble() * 4.5;
      }
      // every expression value eases toward its goal, so nothing ever snaps
      final lg = widget.led;
      final ledOn = lg != null && widget.ledStart != null && DateTime.now().difference(widget.ledStart!).inMilliseconds / 1000 < lg.seconds;
      lmix = lmix + ((ledOn ? 1.0 : 0.0) - lmix) * (1 - math.exp(-dt * 9));
      final tt = widget.timerOf?.call();
      if (tt != null) lastTimer = tt;
      tmix = tmix + ((tt != null ? 1.0 : 0.0) - tmix) * (1 - math.exp(-dt * 6));
      final m = widget.mood;
      final isGl = m == BotMood.sparkle || m == BotMood.joy || m == BotMood.confused || m == BotMood.money || m == BotMood.shy;
      if (isGl) glyph = m;
      gmix = gmix + ((isGl ? 1.0 : 0.0) - gmix) * (1 - math.exp(-dt * 8));
      sad = sad + ((m == BotMood.sad ? 1.0 : 0.0) - sad) * (1 - math.exp(-dt * 5));
      angry = angry + ((m == BotMood.angry ? 1.0 : 0.0) - angry) * (1 - math.exp(-dt * 6));
      think = think + ((m == BotMood.thinking ? 1.0 : 0.0) - think) * (1 - math.exp(-dt * 5));
      double g(double v, double goal, double rate) => v + (goal - v) * (1 - math.exp(-dt * rate));
      open = g(open, m == BotMood.sleepy ? 0.32 : (m == BotMood.focused ? 0.62 : (m == BotMood.surprised ? 1.18 : (m == BotMood.listening ? 1.08 : 1))), 5);
      happy = g(happy, (m == BotMood.happy ? 1 : (m == BotMood.love ? 0.8 : 0)), 5);
      love = g(love, m == BotMood.love ? 1 : 0, 4);
      worry = g(worry, m == BotMood.worried ? 1 : 0, 5);
      dizzy = g(dizzy, m == BotMood.dizzy ? 1 : 0, 6);
      wide = g(wide, m == BotMood.surprised ? 1.06 : 1, 6);
      final goalLook = Offset(widget.look.dx * 0.6, widget.look.dy * 0.5);
      cur = cur + (goalLook - cur) * (1 - math.exp(-dt * 7));
      clock.value = s;
    })..start();
  }

  @override
  void dispose() {
    ticker.dispose();
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _NeoPainter(this, Listenable.merge([clock, widget.presence])),
        ),
      ),
    );
  }
}

class _NeoPainter extends CustomPainter {
  final _NeoBotHeadState st;
  _NeoPainter(this.st, Listenable repaint) : super(repaint: repaint);

  static const _lime = Color(0xFFD8FF2A);
  static const _coral = Color(0xFFFF8A7A);

  @override
  void paint(Canvas canvas, Size size) {
    final w = st.widget;
    final s = size.width;
    final t = st.clock.value;
    final p = w.presence.value.clamp(-0.2, 1.3).toDouble();
    final pc = p.clamp(0.0, 1.0).toDouble();
    final c = Offset(s / 2, s / 2);

    // the glowing dot it shrinks into (and wakes up from)
    final dotA = (1 - pc * 1.6).clamp(0.0, 1.0).toDouble();
    if (dotA > 0.01) {
      final pulse = 0.75 + 0.25 * math.sin(t * 2.2);
      canvas.drawCircle(c, s * 0.085, Paint()..color = _lime.withOpacity(0.28 * dotA * pulse)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.06));
      canvas.drawCircle(c, s * 0.022, Paint()..color = _lime.withOpacity(0.95 * dotA));
    }
    if (pc < 0.04) return;

    // size and fade: leaving = quick squash into the dot, coming back = soft pop with a little overshoot
    final sc = w.appearing ? _ease(0.06, 1, Curves.easeOutBack.transform(pc)) : _ease(0.06, 1, Curves.easeInOutCubic.transform(pc));
    final alpha = (pc / 0.35).clamp(0.0, 1.0).toDouble();
    final eyeOpen = ((pc - 0.6) / 0.35).clamp(0.0, 1.0).toDouble(); // eyes open last / close first

    // the hover: slow bob and a hair of tilt, nothing else
    final bob = math.sin(t * 1.5) * s * 0.022 + math.sin(t * 0.8 + 1) * s * 0.008;
    var dx = 0.0, dy = bob;
    var tilt = math.sin(t * 0.6) * 0.018;
    var happyBoost = 0.0, winkL = 0.0, openMul = 1.0;
    var lookX = st.cur.dx, lookY = st.cur.dy;
    if (st.action != BotAction.none) {
      final dur = switch (st.action) {
        BotAction.wink => 0.8,
        BotAction.nod => 0.9,
        BotAction.shake => 0.8,
        BotAction.yawn => 1.8,
        BotAction.think => 1.4,
        _ => 1.3,
      };
      final ap = (t - st.actionAt) / dur;
      if (ap >= 0 && ap < 1) {
        final b = math.sin(ap * math.pi);
        switch (st.action) {
          case BotAction.wink:
            winkL = b;
            happyBoost = 0.2 * b;
          case BotAction.nod:
            dy += s * 0.035 * math.sin(ap * math.pi * 2);
          case BotAction.shake:
            dx += s * 0.022 * math.sin(ap * math.pi * 5) * (1 - ap);
          case BotAction.yawn:
            openMul = 1 - 0.65 * b;
          case BotAction.think:
            lookX += 0.55 * b;
            lookY -= 0.5 * b;
          case BotAction.none:
            break;
          default: // giggle, dance, celebrate, spin, wave: a soft happy squint and a tiny lift
            happyBoost = b;
            dy -= s * 0.018 * b;
            tilt += 0.05 * math.sin(ap * math.pi * 2);
        }
      }
    }
    final talk = (w.talkOf?.call() ?? 0).clamp(0.0, 1.0).toDouble();

    canvas.save();
    canvas.translate(c.dx + dx, c.dy);
    canvas.scale(sc);
    canvas.translate(-c.dx, -c.dy);
    if (alpha < 1) canvas.saveLayer(Rect.fromLTWH(-s, -s, s * 3, s * 3), Paint()..color = Colors.white.withOpacity(alpha));

    // soft contact shadow that breathes with the hover
    final k = 1 - (bob / (s * 0.06));
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx, s * 0.9), width: s * 0.5 * (0.9 + 0.1 * k), height: s * 0.055),
      Paint()..color = Colors.black.withOpacity(0.32 * (0.7 + 0.3 * k))..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.03),
    );

    canvas.save();
    canvas.translate(c.dx, c.dy + dy - s * 0.02);
    canvas.rotate(tilt);

    final bw = s * 0.72, bh = s * 0.56;
    final body = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: bw, height: bh), Radius.circular(s * 0.2));
    // ears
    for (final sd in [-1.0, 1.0]) {
      final ear = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(sd * (bw / 2 + s * 0.012), 0), width: s * 0.06, height: s * 0.2), Radius.circular(s * 0.03));
      canvas.drawRRect(ear, Paint()..color = const Color(0xFF2A2C31));
      canvas.drawRRect(ear, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Colors.white.withOpacity(0.12));
    }
    // soft eye-coloured glow behind the head
    final eyeCol = Color.lerp(Color.lerp(_lime, _coral, st.love)!, _coral, 0.6 * st.angry)!;
    canvas.drawRRect(body.inflate(s * 0.012), Paint()..color = eyeCol.withOpacity(0.10 + 0.05 * talk)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.07));
    // body: graphite plastic with a light rim
    canvas.drawRRect(
      body,
      Paint()..shader = ui.Gradient.linear(Offset(-bw / 2, -bh / 2), Offset(bw / 2, bh / 2), const [Color(0xFF45484F), Color(0xFF26282D), Color(0xFF17181C)], const [0, 0.55, 1]),
    );
    canvas.drawRRect(
      body.deflate(0.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = ui.Gradient.linear(Offset(0, -bh / 2), Offset(0, bh / 2), [Colors.white.withOpacity(0.38), Colors.white.withOpacity(0.02)]),
    );
    // screen
    final scr = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: bw - s * 0.11, height: bh - s * 0.11), Radius.circular(s * 0.15));
    canvas.drawRRect(scr, Paint()..shader = ui.Gradient.linear(Offset(0, -bh / 2), Offset(0, bh / 2), const [Color(0xFF0B0C0F), Color(0xFF050506)]));
    canvas.save();
    canvas.clipRRect(scr);
    // faint glass reflection
    final gl = Path()
      ..moveTo(-bw / 2, -bh * 0.5)
      ..lineTo(-bw * 0.02, -bh * 0.5)
      ..lineTo(-bw * 0.3, bh * 0.1)
      ..lineTo(-bw / 2, bh * 0.1)
      ..close();
    canvas.drawPath(gl, Paint()..color = Colors.white.withOpacity(0.035));
    // eyes
    final eyeY = lookY * s * 0.02;
    final tm = st.tmix.clamp(0.0, 1.0).toDouble();
    final gm = st.gmix.clamp(0.0, 1.0).toDouble();
    final blinkP = ((t - st.blinkAt) / 0.16);
    final blink = (blinkP >= 0 && blinkP < 1) ? 1 - math.sin(blinkP * math.pi) : 1.0;
    final hp = (st.happy + happyBoost).clamp(0.0, 1.0).toDouble();
    final base = s * 0.2;
    for (final sd in [-1, 1]) {
      var h = base * st.open * openMul * blink * eyeOpen * (1 + 0.12 * talk) * (1 - tm) * (1 - gm) * (1 - 0.3 * st.sad - 0.38 * st.angry - 0.25 * st.think);
      if (sd == -1) h *= (1 - 0.88 * winkL);
      if (st.dizzy > 0.01) h *= 1 + 0.35 * st.dizzy * math.sin(t * 9 + sd * 1.6);
      final ew = s * 0.105 * st.wide;
      final ex = sd * s * 0.125 + lookX * s * 0.04 + st.think * s * 0.035;
      final ey = eyeY - st.think * s * 0.04;
      final ang = sd * (-0.28 * st.worry - 0.2 * st.sad + 0.32 * st.angry);
      canvas.save();
      canvas.translate(ex, ey);
      canvas.rotate(ang);
      final glow = Paint()..color = eyeCol.withOpacity(0.55 + 0.15 * talk)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.04);
      if (tm < 0.97 && gm < 0.97 && hp < 0.98 && h > 0.5) {
        final r = Rect.fromCenter(center: Offset.zero, width: ew, height: math.max(h, ew * 0.5));
        final rr = RRect.fromRectAndRadius(r, Radius.circular(ew / 2));
        canvas.saveLayer(null, Paint()..color = Colors.white.withOpacity(1 - hp));
        canvas.drawRRect(rr.inflate(1.5), glow);
        canvas.drawRRect(rr, Paint()..color = eyeCol);
        canvas.drawRRect(rr.deflate(ew * 0.18), Paint()..color = Colors.white.withOpacity(0.30));
        canvas.restore();
      }
      if (st.angry > 0.05 && h > 0.5) {
        canvas.drawLine(Offset(-ew * 0.9, -h / 2 - s * 0.04), Offset(ew * 0.9, -h / 2 - s * 0.04), Paint()..color = _coral.withOpacity(st.angry * (1 - tm))..strokeWidth = ew * 0.24..strokeCap = StrokeCap.round);
      }
      if (st.sad > 0.05 && sd == 1 && h > 0.5) {
        final ph = (t * 0.7) % 1;
        canvas.drawOval(Rect.fromCenter(center: Offset(ew * 0.1, h / 2 + s * 0.02 + ph * s * 0.1), width: s * 0.034, height: s * 0.05), Paint()..color = const Color(0xFF8FBBFF).withOpacity(st.sad * (1 - ph) * (1 - tm)));
      }
      if (hp > 0.02 && tm < 0.5) {
        // happy: the eye turns into a soft arch
        final aw = ew * 0.95;
        final path = Path()
          ..moveTo(-aw / 2, base * 0.2)
          ..quadraticBezierTo(0, -base * 0.42, aw / 2, base * 0.2);
        canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = ew * 0.42..strokeCap = StrokeCap.round..color = eyeCol.withOpacity(0.55 * hp)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.035));
        canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = ew * 0.36..strokeCap = StrokeCap.round..color = eyeCol.withOpacity(hp * eyeOpen));
      }
      canvas.restore();
    }
    if (st.think > 0.05 && tm < 0.5) {
      for (int i = 0; i < 3; i++) {
        final a = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t * 6 - i * 1.2));
        canvas.drawCircle(Offset(bw * 0.28 + i * s * 0.045, -bh * 0.24 - i * s * 0.02), s * 0.014, Paint()..color = eyeCol.withOpacity(a * st.think));
      }
    }
    if (gm > 0.02 && tm < 0.97) {
      final al = gm * (1 - tm);
      final u = s * 0.1;
      void stroke(Path p, double wd) {
        canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = wd..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = eyeCol.withOpacity(0.5 * al)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.035));
        canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = wd * 0.8..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = eyeCol.withOpacity(al));
      }
      for (final sd in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(sd * s * 0.125 + lookX * s * 0.04, eyeY);
        switch (st.glyph) {
          case BotMood.sparkle:
            final r = u * 0.95 * (1 + 0.1 * math.sin(t * 5 + sd));
            final p = Path()
              ..moveTo(0, -r)
              ..quadraticBezierTo(0, 0, r, 0)
              ..quadraticBezierTo(0, 0, 0, r)
              ..quadraticBezierTo(0, 0, -r, 0)
              ..quadraticBezierTo(0, 0, 0, -r);
            canvas.drawPath(p, Paint()..color = eyeCol.withOpacity(0.5 * al)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.035));
            canvas.drawPath(p, Paint()..color = eyeCol.withOpacity(al));
          case BotMood.joy:
            final wd = u * 0.42;
            stroke(Path()..moveTo(-sd * wd, -wd)..lineTo(sd * wd * 0.8, 0)..lineTo(-sd * wd, wd), u * 0.36);
          case BotMood.confused:
            canvas.rotate(sd * 0.16);
            final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: u * 0.95, height: u * 0.22), Radius.circular(u * 0.11));
            canvas.drawRRect(rr.inflate(1.5), Paint()..color = eyeCol.withOpacity(0.5 * al)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.03));
            canvas.drawRRect(rr, Paint()..color = eyeCol.withOpacity(al));
            canvas.rotate(-sd * 0.16);
            if (sd == 1) {
              final q = TextPainter(text: TextSpan(text: '?', style: TextStyle(fontSize: u * 1.05, fontWeight: FontWeight.w800, color: eyeCol.withOpacity(al))), textDirection: TextDirection.ltr)..layout();
              q.paint(canvas, Offset(u * 0.75, -u * 1.45 + math.sin(t * 4) * 1.5));
            }
          case BotMood.money:
            final d = TextPainter(
              text: TextSpan(text: '\$', style: TextStyle(fontSize: u * 1.9 * (1 + 0.07 * math.sin(t * 6)), fontWeight: FontWeight.w900, color: eyeCol.withOpacity(al), shadows: [Shadow(color: eyeCol.withOpacity(0.7 * al), blurRadius: s * 0.04)])),
              textDirection: TextDirection.ltr,
            )..layout();
            d.paint(canvas, Offset(-d.width / 2, -d.height / 2));
          case BotMood.shy:
            stroke(Path()..moveTo(-u * 0.5, -u * 0.12)..quadraticBezierTo(0, u * 0.5, u * 0.5, -u * 0.12), u * 0.3);
            canvas.drawOval(Rect.fromCenter(center: Offset(0, u * 0.95), width: u * 1.1, height: u * 0.45), Paint()..color = _coral.withOpacity(0.45 * al)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.02));
          default:
            break;
        }
        canvas.restore();
      }
    }
    if (tm > 0.02 && st.lastTimer.isNotEmpty) {
      // the running timer takes the place of the eyes
      final tp = TextPainter(
        text: TextSpan(text: st.lastTimer, style: TextStyle(fontSize: s * 0.2, fontWeight: FontWeight.w700, color: eyeCol.withOpacity(tm), letterSpacing: 1, fontFeatures: const [ui.FontFeature.tabularFigures()], shadows: [Shadow(color: eyeCol.withOpacity(0.65 * tm), blurRadius: s * 0.05)])),
        textDirection: TextDirection.ltr,
      )..layout();
      final maxW = (bw - s * 0.2);
      final k = tp.width > maxW ? maxW / tp.width : 1.0;
      canvas.save();
      canvas.scale(k * (0.88 + 0.12 * tm));
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
    // asleep: little z's drift up across the screen
    final zm = ((0.62 - st.open) / 0.25).clamp(0.0, 1.0).toDouble() * (1 - tm);
    if (zm > 0.02) {
      for (int i = 0; i < 3; i++) {
        final ph = ((t * 0.38) + i / 3) % 1.0;
        final fade = math.sin(ph * math.pi).clamp(0.0, 1.0).toDouble();
        final zs = s * (0.075 + 0.07 * ph);
        final zp = TextPainter(
          text: TextSpan(text: 'z', style: TextStyle(fontSize: zs, fontWeight: FontWeight.w800, fontStyle: FontStyle.italic, color: eyeCol.withOpacity(fade * zm), shadows: [Shadow(color: eyeCol.withOpacity(0.7 * fade * zm), blurRadius: s * 0.03)])),
          textDirection: TextDirection.ltr,
        )..layout();
        final zx = bw * 0.14 + ph * bw * 0.2 + math.sin(ph * 6) * s * 0.01;
        final zy = bh * 0.1 - ph * bh * 0.42;
        zp.paint(canvas, Offset(zx - zp.width / 2, zy - zp.height / 2));
      }
    }
    final lm = st.lmix.clamp(0.0, 1.0).toDouble();
    if (lm > 0.02 && w.led != null && w.ledStart != null) {
      // a scrolling LED message covers the face
      final el = DateTime.now().difference(w.ledStart!).inMilliseconds / 1000;
      canvas.drawRect(scr.outerRect, Paint()..color = const Color(0xFF050506).withOpacity(lm));
      w.led!.paint(canvas, scr.outerRect.deflate(s * 0.03), el, eyeCol, alpha: lm, blur: s * 0.012);
    }
    canvas.restore();
    canvas.restore();
    if (alpha < 1) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NeoPainter old) => true;
}

/// A faint glowing dot for the classic head while it is away.
class PresenceDot extends StatelessWidget {
  final Animation<double> presence;
  final Color color;
  const PresenceDot({super.key, required this.presence, required this.color});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: presence,
      builder: (_, __) {
        final a = (1 - presence.value * 1.6).clamp(0.0, 1.0).toDouble();
        if (a < 0.01) return const SizedBox.shrink();
        return IgnorePointer(
          child: Center(
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color.withOpacity(0.95 * a),
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: color.withOpacity(0.55 * a), blurRadius: 16, spreadRadius: 3)],
              ),
            ),
          ),
        );
      },
    );
  }
}
