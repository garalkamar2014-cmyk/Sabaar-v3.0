import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'logo_path.dart';
import 'theme.dart';

/// Time and energy of the floating logo animation.
class Logo3DClock {
  double t = 0; // seconds
  double phase = 0; // turning, in cycles
  double energy = 0.2; // 0..1: how lively the logo is
}

/// The Sabaar cactus as a floating, turning piece of glass.
class Logo3D extends StatefulWidget {
  final double size;
  final double Function()? energyOf;
  final int layers;
  final bool floor;
  const Logo3D({super.key, required this.size, this.energyOf, this.layers = 24, this.floor = true});
  @override
  State<Logo3D> createState() => _Logo3DState();
}

class _Logo3DState extends State<Logo3D> with SingleTickerProviderStateMixin {
  final clock = Logo3DClock();
  final ValueNotifier<int> frame = ValueNotifier(0);
  late final Ticker ticker;
  Duration last = Duration.zero;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((el) {
      final dt = ((el - last).inMicroseconds / 1e6).clamp(0.0, 0.1);
      last = el;
      clock.t = el.inMicroseconds / 1e6;
      final target = widget.energyOf?.call() ?? 0.2;
      clock.energy += (target - clock.energy) * math.min(1.0, dt * 4);
      clock.phase += dt * (0.05 + clock.energy * 0.32);
      frame.value++;
    })..start();
  }

  @override
  void dispose() {
    ticker.dispose();
    frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.size,
        height: widget.size,
        child: RepaintBoundary(child: CustomPaint(painter: Logo3DPainter(clock, frame, layers: widget.layers, floor: widget.floor))),
      );
}

/// The Sabaar cactus as a floating piece of thick, iridescent glass:
/// stacked layers give the depth, a perspective turn gives the 3D, and the
/// colours slide between the app's navy, teal and lime.
class Logo3DPainter extends CustomPainter {
  final Logo3DClock s;
  final int layers;
  final bool floor;
  Logo3DPainter(this.s, Listenable repaint, {this.layers = 24, this.floor = true}) : super(repaint: repaint);

  int get _layers => layers;
  static const _depth = 3.6; // thickness, in the logo's 24-unit grid

  Color _ramp(double v) {
    v = v.clamp(0.0, 1.0).toDouble();
    final stops = <Color>[
      Color.lerp(C.navy, Colors.black, 0.55)!,
      C.navy,
      C.teal,
      Color.lerp(C.teal, Colors.white, 0.55)!,
      C.limeBright,
      Colors.white,
    ];
    final x = v * (stops.length - 1);
    final i = x.floor().clamp(0, stops.length - 2);
    return Color.lerp(stops[i], stops[i + 1], x - i)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = s.energy;
    final ph = s.phase * 2 * math.pi;
    final yaw = 0.72 * math.sin(ph * 0.9) + 0.10 * math.sin(ph * 2.3);
    final pitch = 0.24 * math.sin(ph * 0.67 + 1.0);
    final sc = size.shortestSide * (0.50 + 0.03 * e) / 24;
    final bob = math.sin(s.t * 1.5) * size.height * 0.02;
    final c = Offset(size.width / 2, size.height / 2 - size.height * 0.02 + bob);

    // halo behind the glass
    final glowR = size.shortestSide * (0.46 + 0.10 * e);
    canvas.drawCircle(
      c,
      glowR,
      Paint()..shader = RadialGradient(colors: [C.teal.withOpacity(0.34 + 0.22 * e), C.limeBright.withOpacity(0.06), Colors.transparent], stops: const [0, 0.55, 1]).createShader(Rect.fromCircle(center: c, radius: glowR)),
    );

    // soft floor glow that shrinks as the logo rises
    if (floor) {
    final lift = (bob / (size.height * 0.02) + 1) / 2; // 0..1
    final floorC = Offset(size.width / 2, size.height * 0.9);
    canvas.save();
    canvas.translate(floorC.dx, floorC.dy);
    canvas.scale(1, 0.16);
    canvas.drawCircle(
      Offset.zero,
      size.shortestSide * (0.30 - 0.03 * lift),
      Paint()..shader = RadialGradient(colors: [C.limeBright.withOpacity(0.38 + 0.2 * e), Colors.transparent]).createShader(Rect.fromCircle(center: Offset.zero, radius: size.shortestSide * 0.3)),
    );
    canvas.restore();
    }

    Matrix4 m(double z) => Matrix4.identity()
      ..translate(c.dx, c.dy)
      ..setEntry(3, 2, -1 / (size.shortestSide * 2.6))
      ..rotateX(pitch)
      ..rotateY(yaw)
      ..translate(0.0, 0.0, z * sc)
      ..scale(sc)
      ..translate(-12.0, -12.0);

    // glow hugging the silhouette
    canvas.save();
    canvas.transform(m(0).storage);
    canvas.drawPath(
      kCactus,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5)
        ..color = C.limeBright.withOpacity(0.28 + 0.3 * e),
    );
    canvas.restore();

    // the body: layers from back to front
    final shift = yaw * 0.28;
    for (int i = 0; i <= _layers; i++) {
      final u = i / _layers;
      final z = (u - 0.5) * _depth;
      canvas.save();
      canvas.transform(m(z).storage);
      final col = _ramp(0.12 + 0.78 * u + shift);
      canvas.drawPath(kCactus, Paint()..color = C.navy.withOpacity(0.05)..isAntiAlias = true);
      canvas.drawPath(
        kCactus,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..isAntiAlias = true
          ..color = col.withOpacity(0.50 + 0.35 * u),
      );
      canvas.restore();
    }

    // front face
    canvas.save();
    canvas.transform(m(_depth / 2).storage);
    const box = Rect.fromLTWH(0, 0, 24, 24);
    canvas.drawPath(
      kCactus,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [C.teal.withOpacity(0.40), Color.lerp(C.navy, Colors.black, 0.4)!.withOpacity(0.62), Color.lerp(C.navy, Colors.black, 0.5)!.withOpacity(0.62), C.limeBright.withOpacity(0.28)],
          stops: const [0, 0.4, 0.72, 1],
        ).createShader(box),
    );
    // bright, colour-shifting rim
    canvas.drawPath(
      kCactus,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.42
        ..shader = SweepGradient(
          center: Alignment.center,
          transform: GradientRotation(ph * 0.8),
          colors: [C.limeBright, Colors.white, C.teal, Color.lerp(C.teal, Colors.white, 0.6)!, C.limeBright],
        ).createShader(box),
    );
    // specular streak
    canvas.drawPath(
      kCactus,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.55)
        ..shader = LinearGradient(
          begin: Alignment(-1 + 0.6 * math.sin(ph), -1),
          end: Alignment(0.2, 0.5),
          colors: [Colors.white.withOpacity(0.95), Colors.white.withOpacity(0)],
        ).createShader(box),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

