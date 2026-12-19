import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'sub_page.dart';

/// Draw your signature with a finger and keep it. It is placed on contracts and proposals.
class SignaturePage extends StatefulWidget {
  const SignaturePage({super.key});
  @override
  State<SignaturePage> createState() => _SignaturePageState();
}

class _SignaturePageState extends State<SignaturePage> {
  final List<List<Offset>> _strokes = [];
  Size _box = const Size(300, 240);
  bool _busy = false;

  static const Color _ink = Color(0xFF1D2A4A);

  void _start(Offset p) => setState(() => _strokes.add([p]));
  void _move(Offset p) {
    if (_strokes.isEmpty) return;
    setState(() => _strokes.last.add(p));
  }

  Path _pathOf(List<Offset> pts) {
    final path = Path();
    if (pts.isEmpty) return path;
    path.moveTo(pts.first.dx, pts.first.dy);
    if (pts.length == 1) {
      path.lineTo(pts.first.dx + 0.1, pts.first.dy + 0.1);
      return path;
    }
    for (int i = 1; i < pts.length - 1; i++) {
      final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  Future<void> _save(AppState s) async {
    if (_strokes.isEmpty || _busy) return;
    setState(() => _busy = true);
    // crop to the ink and scale to a fixed width, transparent background
    double minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
    for (final st in _strokes) {
      for (final o in st) {
        minX = math.min(minX, o.dx);
        minY = math.min(minY, o.dy);
        maxX = math.max(maxX, o.dx);
        maxY = math.max(maxY, o.dy);
      }
    }
    const pad = 10.0;
    final w = math.max(maxX - minX, 24.0) + pad * 2;
    final h = math.max(maxY - minY, 24.0) + pad * 2;
    final scale = 640 / w;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec, Rect.fromLTWH(0, 0, w * scale, h * scale));
    c.scale(scale);
    c.translate(pad - minX, pad - minY);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _ink;
    for (final st in _strokes) {
      c.drawPath(_pathOf(st), paint);
    }
    final img = await rec.endRecording().toImage((w * scale).round(), (h * scale).round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    s.profile.sig = base64Encode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    s.touch();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final has = s.profile.sig.isNotEmpty;
    return Scaffold(
      body: AppBackground(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 30),
          children: [
            PageHeader(
              title: 'SIGNATURE',
              sub: 'Sign inside the box',
              leading: SquareBtn(
                bg: C.cream,
                onTap: () => Navigator.of(context).maybePop(),
                child: Icon(Icons.arrow_back_rounded, size: 20, color: kNeo ? const Color(0xFF15161A) : C.navy),
              ),
              actions: const [],
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Container(
                height: 280,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kNeo ? 34 : 26)),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(builder: (ctx, cons) {
                  _box = Size(cons.maxWidth, cons.maxHeight);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (d) => _start(d.localPosition),
                    onPanUpdate: (d) => _move(d.localPosition),
                    child: CustomPaint(
                      size: _box,
                      painter: _PadPainter(_strokes, _pathOf, _ink),
                      child: _strokes.isEmpty
                          ? Center(child: Text('Draw your signature here', style: inter(13, color: const Color(0xFFA0A6AE))))
                          : const SizedBox.expand(),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(children: [
                Expanded(child: PBtn('CLEAR', () => setState(() => _strokes.clear()))),
                const SizedBox(width: 10),
                Expanded(child: PBtn('SAVE', () => _save(s), primary: true)),
              ]),
            ),
            if (has) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: PBtn('DELETE SAVED SIGNATURE', () async {
                  final ok = await confirmPopup(context, 'Delete your signature?', 'DELETE', warn: 'It will no longer appear on contracts and proposals.');
                  if (ok && context.mounted) {
                    s.profile.sig = '';
                    s.touch();
                    Navigator.of(context).pop();
                  }
                }, danger: true),
              ),
            ],
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(32, 16, 32, 0),
              child: Text('Your signature is saved on this phone and printed on the contracts and proposals you share.', style: inter(10, color: C.muted)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Path Function(List<Offset>) pathOf;
  final Color ink;
  _PadPainter(this.strokes, this.pathOf, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    // a faint baseline to sign on
    canvas.drawLine(Offset(24, size.height - 56), Offset(size.width - 24, size.height - 56), Paint()
      ..color = const Color(0xFFE2E5E9)
      ..strokeWidth = 1.2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    for (final st in strokes) {
      canvas.drawPath(pathOf(st), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PadPainter old) => true;
}
