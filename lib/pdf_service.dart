import 'dart:ui' as ui;
import 'dart:ui' show Canvas, Color, Offset, Paint, RRect, Radius, Rect, TextAlign, TextDirection, TextLeadingDistribution;
import 'package:flutter/painting.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'models.dart';
import 'l10n.dart' show tr, isAr, ltr;
import 'theme.dart' show money, dPill;

/// The invoice is drawn with Flutter's own text engine (the same fonts and
/// Arabic shaping as the app) and placed in the PDF as a sharp image.
/// This keeps Arabic letters joined correctly and the pills perfectly round.
class PdfService {
  static const _navy = Color(0xFF1D2A4A);
  static const _lime = Color(0xFFA6C93B);
  static const _cell = Color(0xFFEAEAEA);
  static const _ink = Color(0xFF2B2B2B);

  static const double _w = 430;
  static const double _m = 30; // page margin
  static const double _k = 4; // render scale

  static Future<void> share(Invoice inv, Project p, Profile me) async {
    final ar = isAr;
    final family = ar ? 'BalooBhaijaan2' : 'Inter';
    final dir = ar ? TextDirection.rtl : TextDirection.ltr;

    // mirrors an x-range for right-to-left pages
    double mx(double x, double w) => ar ? _w - x - w : x;

    TextPainter tp(String t, double size, {FontWeight w = FontWeight.w400, Color c = _ink, double? maxW, TextAlign align = TextAlign.start}) {
      final painter = TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(
            fontFamily: family,
            fontSize: size,
            fontWeight: w,
            color: c,
            height: ar ? 1.3 : null,
            leadingDistribution: ar ? TextLeadingDistribution.even : null,
          ),
        ),
        textDirection: dir,
        textAlign: align,
        maxLines: 1,
        ellipsis: '…',
      );
      painter.layout(maxWidth: maxW ?? double.infinity);
      return painter;
    }

    final cw = _w - _m * 2; // content width
    // ---- table geometry (left-to-right order, mirrored later) ----
    const gap = 4.0;
    const wNo = 26.0, wCount = 36.0, wUnit = 48.0, wTotal = 56.0;
    final wTask = cw - (wNo + wCount + wUnit + wTotal + gap * 4);
    final xNo = _m;
    final xTask = xNo + wNo + gap;
    final xCount = xTask + wTask + gap;
    final xUnit = xCount + wCount + gap;
    final xTotal = xUnit + wUnit + gap;

    final n = inv.lines.length;
    final colH = 8 + 22.0 * n;

    // ---- measure the header block so we know the page height ----
    double y = _m;
    final name = tp(p.name.toUpperCase(), 24, w: FontWeight.w700, c: _navy, maxW: cw);
    final clientLines = <TextPainter>[
      tp(p.client.isEmpty ? tr('CLIENT NAME') : p.client.toUpperCase(), 9.5, maxW: cw),
      tp(p.city.isEmpty ? tr('City, Country') : p.city, 9.5, w: FontWeight.w300, maxW: cw),
      tp(tr('TEL: ${ltr(p.phone.isEmpty ? '+XXX XX XXX XXXX' : p.phone)}'), 9.5, w: FontWeight.w300, maxW: cw),
      if (p.email.isNotEmpty) tp(p.email, 9.5, w: FontWeight.w300, maxW: cw),
    ];
    final meLines = <TextPainter>[
      tp(me.name.toUpperCase(), 9.5, maxW: cw),
      tp(me.city, 9.5, w: FontWeight.w300, maxW: cw),
      tp(tr('TEL: ${ltr(me.phone)}'), 9.5, w: FontWeight.w300, maxW: cw),
      if (me.email.isNotEmpty) tp(me.email, 9.5, w: FontWeight.w300, maxW: cw),
    ];

    final yName = y;
    y += name.height + 8;
    final yClient = y;
    for (final l in clientLines) {
      y += l.height;
    }
    y += 14;
    final yMe = y;
    for (final l in meLines) {
      y += l.height;
    }
    y += 6 + 0.8 + 16;
    final yHead = y;
    const headH = 26.0;
    y += headH + 5;
    final yTable = y;
    final tableBottom = yTable + colH;

    const footCardH = 14 + 15 + 8 + 22 + 14.0;
    const footLabelH = 18.0;
    final footBlock = footLabelH + 6 + footCardH;
    final pageH = (tableBottom + 16 + footBlock + _m) > 520 ? (tableBottom + 16 + footBlock + _m) : 520.0;

    // ---- draw ----
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, Rect.fromLTWH(0, 0, _w * _k, pageH * _k));
    canvas.scale(_k);
    canvas.drawRect(Rect.fromLTWH(0, 0, _w, pageH), Paint()..color = const Color(0xFFFFFFFF));

    void paintAt(TextPainter t, double x, double yy) => t.paint(canvas, Offset(x, yy));
    // text pinned to the start edge of a box (left in English, right in Arabic)
    void startText(TextPainter t, double bx, double bw, double yy, {double pad = 0}) {
      final x = ar ? bx + bw - pad - t.width : bx + pad;
      paintAt(t, x, yy);
    }

    void endText(TextPainter t, double bx, double bw, double yy) {
      final x = ar ? bx : bx + bw - t.width;
      paintAt(t, x, yy);
    }

    void centerText(TextPainter t, double bx, double bw, double by, double bh) {
      paintAt(t, bx + (bw - t.width) / 2, by + (bh - t.height) / 2);
    }

    void roundBox(double x, double yy, double w, double h, double r, Color c) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, yy, w, h), Radius.circular(r)), Paint()..color = c..isAntiAlias = true);
    }

    // titles + addresses
    startText(name, _m, cw, yName);
    double yy = yClient;
    for (final l in clientLines) {
      startText(l, _m, cw, yy);
      yy += l.height;
    }
    yy = yMe;
    for (final l in meLines) {
      endText(l, _m, cw, yy);
      yy += l.height;
    }
    final lineW = 30.0;
    canvas.drawRect(Rect.fromLTWH(ar ? _m : _w - _m - lineW, yy + 6, lineW, 0.8), Paint()..color = _ink);

    // headers
    void head(String t, double x, double w) {
      final parts = tr(t).split('\n');
      final ps = [for (final s in parts) tp(s, 8.5, w: FontWeight.w300, align: TextAlign.center)];
      double h = 0;
      for (final q in ps) {
        h += q.height;
      }
      double hy = yHead + (headH - h) / 2;
      for (final q in ps) {
        paintAt(q, mx(x, w) + (w - q.width) / 2, hy);
        hy += q.height;
      }
    }

    head('No.', xNo, wNo);
    head('TASKS', xTask, wTask);
    head('COUNT', xCount, wCount);
    head('UNIT\nPRICE', xUnit, wUnit);
    head('TOTAL\nPRICE', xTotal, wTotal);

    // columns
    void column(double x, double w, List<String> cells, {bool left = false}) {
      final bx = mx(x, w);
      roundBox(bx, yTable, w, colH, 11, _cell);
      for (int i = 0; i < cells.length; i++) {
        final cy = yTable + 4 + 22.0 * i;
        final t = tp(cells[i], 9.5, w: FontWeight.w300, maxW: left ? w - 20 : w - 4);
        if (left) {
          startText(t, bx, w, cy + (22 - t.height) / 2, pad: 10);
        } else {
          centerText(t, bx, w, cy, 22);
        }
      }
    }

    column(xNo, wNo, [for (int i = 0; i < n; i++) '${i + 1}']);
    column(xTask, wTask, [for (final l in inv.lines) l.name], left: true);
    column(xCount, wCount, [for (final l in inv.lines) _n(l.qty)]);
    column(xUnit, wUnit, [for (final l in inv.lines) _n(l.rate)]);
    column(xTotal, wTotal, [for (final l in inv.lines) money(l.total)]);

    // footer
    final cardY = pageH - _m - footCardH;
    final labelY = cardY - 6 - footLabelH;
    final lbl = tp(tr('INVOICE'), 13, w: FontWeight.w300);
    startText(lbl, _m, cw, labelY);
    roundBox(_m, cardY, cw, footCardH, 14, _cell);

    final numLabel = tp(tr('INVOICE NUMBER:') + ' ', 9.5, w: FontWeight.w700);
    final numValue = tp(inv.code, 9.5);
    final numW = numLabel.width + numValue.width;
    final numY = cardY + 14;
    final numX = ar ? _m + cw - 14 - numW : _m + 14;
    if (ar) {
      // label sits on the right, value to its left
      paintAt(numLabel, _m + cw - 14 - numLabel.width, numY);
      paintAt(numValue, _m + cw - 14 - numLabel.width - numValue.width, numY);
    } else {
      paintAt(numLabel, numX, numY);
      paintAt(numValue, numX + numLabel.width, numY);
    }

    // pills: perfectly round ends (radius = half the height)
    const pillH = 22.0;
    final pillY = numY + 15 + 8;
    double pillWidth(TextPainter t) => t.width + 28;
    void pill(TextPainter t, double x, Color bg) {
      final w = pillWidth(t);
      roundBox(x, pillY, w, pillH, pillH / 2, bg);
      paintAt(t, x + 14, pillY + (pillH - t.height) / 2);
    }

    final status = tp(tr(inv.paid ? 'PAID' : 'UNPAID'), 8.5, w: FontWeight.w700, c: const Color(0xFFFFFFFF));
    final due = tp(dPill(inv.due), 8.5, w: FontWeight.w700, c: _navy);
    final total = tp(tr('TOTAL: ${money(inv.total)} ${inv.cur}'), 8.5, w: FontWeight.w700, c: const Color(0xFFFFFFFF));
    final inner = cw - 28;
    final innerX = _m + 14;
    // English: status, due ... total   |   Arabic: mirrored
    double sx = ar ? innerX + inner - pillWidth(status) : innerX;
    pill(status, sx, _navy);
    double dx = ar ? sx - 10 - pillWidth(due) : sx + pillWidth(status) + 10;
    pill(due, dx, _lime);
    double tx = ar ? innerX : innerX + inner - pillWidth(total);
    pill(total, tx, _navy);

    final img = await rec.endRecording().toImage((_w * _k).round(), (pageH * _k).round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = data!.buffer.asUint8List();

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(_w, pageH),
        build: (ctx) => pw.Image(pw.MemoryImage(bytes), width: _w, height: pageH, fit: pw.BoxFit.fill),
      ),
    );

    await Printing.sharePdf(bytes: await doc.save(), filename: 'invoice-${inv.code.substring(1)}.pdf');
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}
