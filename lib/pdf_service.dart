import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'models.dart';
import 'theme.dart' show money, dPill, kCurrency;

class PdfService {
  static const _navy = PdfColor.fromInt(0xFF1D2A4A);
  static const _lime = PdfColor.fromInt(0xFFA6C93B);
  static const _cell = PdfColor.fromInt(0xFFEAEAEA);
  static const _ink = PdfColor.fromInt(0xFF2B2B2B);

  static Future<void> share(Invoice inv, Project p, Profile me) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final light = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Light.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));

    pw.TextStyle ts(double s, {pw.Font? f, PdfColor c = _ink}) => pw.TextStyle(font: f ?? regular, fontSize: s, color: c);

    pw.Widget pill(String t, PdfColor bg, PdfColor fg) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: pw.BoxDecoration(color: bg, borderRadius: pw.BorderRadius.circular(14)),
          child: pw.Text(t, style: ts(8.5, f: bold, c: fg)),
        );

    pw.Widget cell(String t, {bool left = false}) => pw.SizedBox(
          height: 22,
          child: pw.Align(
            alignment: left ? pw.Alignment.centerLeft : pw.Alignment.center,
            child: pw.Padding(
              padding: pw.EdgeInsets.symmetric(horizontal: left ? 10 : 2),
              child: pw.Text(t, style: ts(9.5, f: light)),
            ),
          ),
        );

    pw.Widget colBox(double? w, List<pw.Widget> cells) {
      final box = pw.Container(
        width: w,
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        decoration: pw.BoxDecoration(color: _cell, borderRadius: pw.BorderRadius.circular(12)),
        child: pw.Column(children: cells),
      );
      return w == null ? pw.Expanded(child: box) : box;
    }

    pw.Widget head(String t, double? w) {
      final h = pw.Center(child: pw.Text(t, textAlign: pw.TextAlign.center, style: ts(8.5, f: light)));
      return w == null ? pw.Expanded(child: h) : pw.SizedBox(width: w, child: h);
    }

    final gap = pw.SizedBox(width: 4);

    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(430, 520, marginAll: 30),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(p.name.toUpperCase(), style: ts(24, f: bold, c: _navy)),
            pw.SizedBox(height: 8),
            pw.Text(p.client.isEmpty ? 'CLIENT NAME' : p.client.toUpperCase(), style: ts(9.5)),
            pw.Text(p.city.isEmpty ? 'City, Country' : p.city, style: ts(9.5, f: light)),
            pw.Text('TEL: ${p.phone.isEmpty ? '+XXX XX XXX XXXX' : p.phone}', style: ts(9.5, f: light)),
            if (p.email.isNotEmpty) pw.Text(p.email, style: ts(9.5, f: light)),
            pw.SizedBox(height: 14),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text(me.name.toUpperCase(), style: ts(9.5)),
                pw.Text(me.city, style: ts(9.5, f: light)),
                pw.Text('TEL: ${me.phone}', style: ts(9.5, f: light)),
                if (me.email.isNotEmpty) pw.Text(me.email, style: ts(9.5, f: light)),
                pw.SizedBox(height: 6),
                pw.Container(width: 30, height: 0.8, color: _ink),
              ]),
            ),
            pw.SizedBox(height: 16),
            pw.Row(children: [head('No.', 26), gap, head('TASKS', null), gap, head('COUNT', 36), gap, head('UNIT\nPRICE', 48), gap, head('TOTAL\nPRICE', 56)]),
            pw.SizedBox(height: 5),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              colBox(26, [for (int i = 0; i < inv.lines.length; i++) cell('${i + 1}')]),
              gap,
              colBox(null, [for (final l in inv.lines) cell(l.name, left: true)]),
              gap,
              colBox(36, [for (final l in inv.lines) cell(_n(l.qty))]),
              gap,
              colBox(48, [for (final l in inv.lines) cell(_n(l.rate))]),
              gap,
              colBox(56, [for (final l in inv.lines) cell(money(l.total))]),
            ]),
            pw.Spacer(),
            pw.Text('INVOICE', style: ts(13, f: light)),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(color: _cell, borderRadius: pw.BorderRadius.circular(16)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.RichText(
                  text: pw.TextSpan(children: [
                    pw.TextSpan(text: 'INVOICE NUMBER: ', style: ts(9.5, f: bold)),
                    pw.TextSpan(text: inv.code, style: ts(9.5)),
                  ]),
                ),
                pw.SizedBox(height: 8),
                pw.Row(children: [
                  pill(inv.paid ? 'PAID' : 'UNPAID', _navy, PdfColors.white),
                  pw.SizedBox(width: 10),
                  pill(dPill(inv.due), _lime, _navy),
                  pw.Spacer(),
                  pill('TOTAL: ${money(inv.total)} $kCurrency', _navy, PdfColors.white),
                ]),
              ]),
            ),
          ],
        ),
      ),
    );

    await Printing.sharePdf(bytes: await doc.save(), filename: 'invoice-${inv.code.substring(1)}.pdf');
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}
