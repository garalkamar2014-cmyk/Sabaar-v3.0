import 'dart:ui' as ui;
import 'package:flutter/material.dart' hide Text;
import '../theme.dart';
import '../l10n.dart';

/// "Received this week": soft bars, or a smooth glowing line. A small switch flips between them; tapping a day selects it.
class WeekChart extends StatefulWidget {
  final String title, total;
  final List<double> vals;
  final List<String> labels;
  const WeekChart({super.key, required this.title, required this.total, required this.vals, required this.labels});
  @override
  State<WeekChart> createState() => _WeekChartState();
}

class _WeekChartState extends State<WeekChart> with SingleTickerProviderStateMixin {
  static bool _line = false; // remembered while the app is open
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  int? _sel;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _set(bool line) {
    if (_line == line) return;
    setState(() => _line = line);
    _c.forward(from: 0);
  }

  Color get _lc => kNeoLight ? C.limeInk : C.limeBright;

  Widget _switch() {
    Widget seg(IconData ic, bool on, VoidCallback f) => GestureDetector(
          onTap: f,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 30,
            height: 24,
            decoration: BoxDecoration(color: on ? _lc : Colors.transparent, borderRadius: BorderRadius.circular(12)),
            child: Icon(ic, size: 15, color: on ? (kNeoLight ? Colors.white : const Color(0xFF15161A)) : C.muted),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: C.barDim.withOpacity(0.5), borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        seg(Icons.bar_chart_rounded, !_line, () => _set(false)),
        seg(Icons.show_chart_rounded, _line, () => _set(true)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vals;
    final n = v.length;
    final hi = n - 1;
    final sel = _sel ?? hi;
    final maxV = v.fold<double>(0, (a, b) => b > a ? b : a);
    const area = 88.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(widget.title, style: inter(15, w: FontWeight.w300, color: C.ink))),
        Text(widget.total, style: inter(12, w: FontWeight.w800, color: C.limeInk)),
        const SizedBox(width: 10),
        _switch(),
      ]),
      const SizedBox(height: 14),
      SizedBox(
        height: area,
        child: LayoutBuilder(builder: (ctx, cs) {
          final w = cs.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => setState(() => _sel = (d.localPosition.dx / (w / n)).floor().clamp(0, n - 1)),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: _line
                  ? AnimatedBuilder(
                      key: const ValueKey('line'),
                      animation: _c,
                      builder: (_, __) => CustomPaint(
                        size: Size(w, area),
                        painter: _LinePainter(v, maxV, sel, Curves.easeOutCubic.transform(_c.value), _lc, C.muted, kNeoLight),
                      ),
                    )
                  : Row(key: const ValueKey('bars'), crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (int i = 0; i < n; i++)
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            if (i == sel && v[i] > 0)
                              Container(
                                margin: const EdgeInsets.only(bottom: 5),
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(color: kNeoLight ? const Color(0xFF15161A) : Colors.white, borderRadius: BorderRadius.circular(10)),
                                child: FittedBox(child: Text(money(v[i]), style: inter(9, w: FontWeight.w800, color: kNeoLight ? Colors.white : const Color(0xFF15161A)))),
                              ),
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: maxV <= 0 ? 0.0 : v[i] / maxV),
                              duration: const Duration(milliseconds: 800),
                              curve: Curves.easeOutCubic,
                              builder: (_, f, __) => Container(
                                height: 22 + 42 * f,
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(color: i == sel ? C.limeBright : C.barDim, borderRadius: BorderRadius.circular(18)),
                              ),
                            ),
                          ]),
                        ),
                    ]),
            ),
          );
        }),
      ),
      const SizedBox(height: 8),
      Row(children: [
        for (int i = 0; i < n; i++)
          Expanded(
            child: Center(child: Text(widget.labels[i], style: inter(10, w: i == sel ? FontWeight.w800 : FontWeight.w400, color: i == sel ? C.ink : C.muted))),
          ),
      ]),
    ]);
  }
}

class _LinePainter extends CustomPainter {
  final List<double> v;
  final double maxV;
  final int sel;
  final double t;
  final Color line, muted;
  final bool light;
  _LinePainter(this.v, this.maxV, this.sel, this.t, this.line, this.muted, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    final n = v.length;
    final cw = size.width / n;
    const top = 26.0, bot = 8.0;
    final h = size.height - top - bot;
    final pts = [for (int i = 0; i < n; i++) Offset((i + 0.5) * cw, top + h * (1 - (maxV <= 0 ? 0.0 : v[i] / maxV)))];

    // faint guide lines
    final guide = Paint()..color = muted.withOpacity(0.12)..strokeWidth = 1;
    for (int g = 0; g < 3; g++) {
      final y = top + h * g / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
    }

    // smooth curve: flat tangents at every point, so it never overshoots
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (int i = 0; i < n - 1; i++) {
      final a = pts[i], b = pts[i + 1];
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final m = path.computeMetrics().first;
    final shown = m.extractPath(0, m.length * t);

    // fill under the curve
    final fill = Path.from(shown);
    final end = m.getTangentForOffset(m.length * t)?.position ?? pts.last;
    fill.lineTo(end.dx, size.height);
    fill.lineTo(pts[0].dx, size.height);
    fill.close();
    canvas.drawPath(fill, Paint()..shader = ui.Gradient.linear(Offset(0, top), Offset(0, size.height), [line.withOpacity(0.28), line.withOpacity(0.0)]));

    // glow + line
    canvas.drawPath(shown, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..strokeCap = StrokeCap.round..color = line.withOpacity(0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawPath(shown, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.6..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = line);

    // small dots on every day
    for (int i = 0; i < n; i++) {
      if (pts[i].dx > end.dx + 1) break;
      canvas.drawCircle(pts[i], 2.2, Paint()..color = line.withOpacity(0.55));
    }

    // selected day: halo, dot and a value tag
    final p = pts[sel];
    if (p.dx <= end.dx + 1) {
      canvas.drawLine(Offset(p.dx, p.dy), Offset(p.dx, size.height), Paint()..color = line.withOpacity(0.25)..strokeWidth = 1);
      canvas.drawCircle(p, 9, Paint()..color = line.withOpacity(0.25));
      canvas.drawCircle(p, 4.6, Paint()..color = light ? const Color(0xFF15161A) : Colors.white);
      if (v[sel] > 0) {
        final tp = TextPainter(
          text: TextSpan(text: money(v[sel]), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: light ? Colors.white : const Color(0xFF15161A))),
          textDirection: TextDirection.ltr,
        )..layout();
        final bw = tp.width + 16, bh = 20.0;
        final bx = (p.dx - bw / 2).clamp(0.0, size.width - bw).toDouble();
        final by = (p.dy - 12 - bh).clamp(0.0, size.height).toDouble();
        final r = RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(10));
        canvas.drawRRect(r, Paint()..color = light ? const Color(0xFF15161A) : Colors.white);
        tp.paint(canvas, Offset(bx + 8, by + (bh - tp.height) / 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter o) => true;
}
