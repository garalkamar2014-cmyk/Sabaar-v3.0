import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Canvas, Color, Offset, Paint, RRect, Radius, Rect, TextAlign, TextDirection, TextLeadingDistribution;
import 'package:flutter/painting.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'extras.dart';
import 'models.dart';
import 'theme.dart' show money, kCurrency;

String _dateLong(DateTime d, bool ar) {
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const arm = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
  return ar ? '${d.day} ${arm[d.month - 1]} ${d.year}' : '${d.day} ${en[d.month - 1]} ${d.year}';
}

/// Default wording of proposals and contracts. Every section is plain text the user can edit
/// by hand or by voice. The price table of a proposal is added from its quote when it is made.
class DocTemplates {
  static DocItem proposal(AppState s, Project p, {Invoice? quote, String lang = 'en'}) {
    final ar = lang == 'ar';
    final me = s.profile;
    final client = p.clientObj?.name ?? '';
    final due = _dateLong(p.due, ar);
    final tasks = p.tasks.map((t) => '• ${t.name}').join('\n');
    return DocItem(
      id: s.newId(),
      kind: 'proposal',
      projectId: p.id,
      title: ar ? 'عرض سعر وخطة عمل: ${p.name}' : 'Proposal: ${p.name}',
      lang: lang,
      quoteId: quote?.id ?? '',
      at: DateTime.now(),
      sections: [
        DocSection(ar ? 'مقدمة' : 'Introduction',
            ar ? 'مرحباً ${client.isEmpty ? '' : client}،\nيسعدني تقديم هذا العرض لمشروع "${p.name}". يوضح العرض نطاق العمل والمدة والتكلفة.' : 'Hello ${client.isEmpty ? '' : client},\nThank you for the opportunity. This proposal explains the scope, timeline and cost of "${p.name}".'),
        DocSection(ar ? 'نطاق العمل' : 'Scope of work', tasks.isEmpty ? (ar ? 'يُحدَّد النطاق بالاتفاق مع العميل.' : 'The scope will be agreed with the client.') : tasks),
        DocSection(ar ? 'المخرجات' : 'Deliverables', ar ? 'الملفات النهائية بصيغ جاهزة للطباعة والنشر الرقمي.' : 'Final files in print-ready and digital formats.'),
        DocSection(ar ? 'الجدول الزمني' : 'Timeline', ar ? 'موعد التسليم المتوقع: $due.' : 'Expected delivery: $due.'),
        DocSection(ar ? 'الشروط' : 'Terms',
            me.terms.trim().isNotEmpty ? me.terms.trim() : (ar ? 'دفعة مقدمة 50% قبل البدء والباقي عند التسليم. يشمل السعر جولتين من التعديلات.' : '50% deposit before starting, the rest on delivery. The price includes two rounds of revisions.')),
        DocSection(ar ? 'الخطوة التالية' : 'Next step', ar ? 'للموافقة يكفي الرد على هذه الرسالة وسنبدأ فوراً.' : 'Reply to approve and we will start right away.'),
      ],
    );
  }

  static DocItem contract(AppState s, Project p, {String lang = 'en'}) {
    final ar = lang == 'ar';
    final me = s.profile;
    final client = p.clientObj?.name ?? (ar ? 'العميل' : 'the Client');
    final due = _dateLong(p.due, ar);
    final price = s.invoicesOf(p.id).where((i) => i.quote).fold<double>(0, (a, i) => a + i.total);
    final cur = s.invoicesOf(p.id).where((i) => i.quote).isEmpty ? kCurrency : s.invoicesOf(p.id).firstWhere((i) => i.quote).cur;
    final priceText = price > 0 ? '${money(price)} $cur' : (ar ? 'حسب العرض المتفق عليه' : 'as per the agreed quote');
    return DocItem(
      id: s.newId(),
      kind: 'contract',
      projectId: p.id,
      title: ar ? 'عقد: ${p.name}' : 'Agreement: ${p.name}',
      lang: lang,
      at: DateTime.now(),
      sections: [
        DocSection(ar ? 'الأطراف' : 'Parties', ar ? 'الطرف الأول (المصمم): ${me.name}، ${me.city}.\nالطرف الثاني (العميل): $client.' : 'Designer: ${me.name}, ${me.city}.\nClient: $client.'),
        DocSection(ar ? 'نطاق العمل' : 'Scope of work', ar ? 'يلتزم الطرف الأول بتنفيذ مشروع "${p.name}" وفق ما تم الاتفاق عليه.' : 'The Designer will deliver the project "${p.name}" as agreed.'),
        DocSection(ar ? 'المقابل والدفع' : 'Payment', ar ? 'إجمالي المقابل: $priceText. دفعة مقدمة 50% قبل البدء والباقي عند التسليم.' : 'Total fee: $priceText. 50% deposit before work starts, the balance on delivery.'),
        DocSection(ar ? 'مدة التنفيذ' : 'Deadline', ar ? 'يتم التسليم بحلول $due، بشرط تزويد الطرف الأول بالمحتوى والملاحظات في وقتها.' : 'Delivery by $due, provided content and feedback are supplied on time.'),
        DocSection(ar ? 'التعديلات' : 'Revisions', ar ? 'يشمل المقابل ${p.revAllowed > 0 ? p.revAllowed : 2} جولات تعديل. أي جولات إضافية تُحتسب بمقابل منفصل.' : 'The fee includes ${p.revAllowed > 0 ? p.revAllowed : 2} rounds of revisions. Extra rounds are billed separately.'),
        DocSection(ar ? 'الملكية الفكرية' : 'Ownership', ar ? 'تنتقل حقوق الاستخدام النهائية للعميل بعد سداد كامل المقابل. يحق للمصمم عرض العمل ضمن أعماله.' : 'Usage rights transfer to the Client after full payment. The Designer may show the work in their portfolio.'),
        DocSection(ar ? 'الإلغاء' : 'Cancellation', ar ? 'عند الإلغاء يستحق الطرف الأول مقابل ما تم إنجازه حتى تاريخه، والدفعة المقدمة غير مستردة.' : 'If the project is cancelled, the Designer is paid for work done so far and the deposit is non-refundable.'),
      ],
    );
  }
}

class _Blk {
  final double h;
  final void Function(Canvas c, double y) draw;
  _Blk(this.h, this.draw);
}

/// A4 pages drawn with Flutter's text engine (correct Arabic shaping), placed in a PDF as images.
class DocPdf {
  static const _navy = Color(0xFF1D2A4A);
  static const _lime = Color(0xFFA6C93B);
  static const _ink = Color(0xFF2B2B2B);
  static const _soft = Color(0xFFF1F2F0);
  static const double _w = 595, _h = 842, _m = 44, _k = 3;

  static String fileName(DocItem d) => '${d.kind}-${d.title.replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_')}.pdf';

  static Future<void> share(DocItem d, AppState s) async => Printing.sharePdf(bytes: await build(d, s), filename: fileName(d));

  static Future<Uint8List> build(DocItem d, AppState s) async {
    final ar = d.lang == 'ar';
    final family = ar ? 'BalooBhaijaan2' : 'Inter';
    final dir = ar ? TextDirection.rtl : TextDirection.ltr;
    final cw = _w - _m * 2;
    final me = s.profile;
    final p = s.project(d.projectId);
    final client = p?.clientObj?.name ?? '';

    TextPainter tp(String t, double size, {FontWeight w = FontWeight.w400, Color c = _ink, double? width, TextAlign? align}) {
      final x = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: family, fontSize: size, fontWeight: w, color: c, height: ar ? 1.55 : 1.45, leadingDistribution: TextLeadingDistribution.even)),
        textDirection: dir,
        textAlign: align ?? TextAlign.start,
      );
      x.layout(maxWidth: width ?? cw);
      return x;
    }

    final blocks = <_Blk>[];
    void gap(double g) => blocks.add(_Blk(g, (c, y) {}));
    void text(String t, double size, {FontWeight w = FontWeight.w400, Color c = _ink}) {
      final x = tp(t, size, w: w, c: c);
      blocks.add(_Blk(x.height, (cv, y) => x.paint(cv, Offset(0, y))));
    }

    // header band
    final title = tp(d.title, 24, w: FontWeight.w800, c: Colors0.white, width: cw - 36);
    final sub = tp([if (client.isNotEmpty) client, _dateLong(d.at, ar)].join('   ·   '), 11, c: const Color(0xFFD8E4A8), width: cw - 36);
    final bandH = 28 + title.height + 6 + sub.height + 24;
    blocks.add(_Blk(bandH, (cv, y) {
      cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, y, cw, bandH), const Radius.circular(22)), Paint()..color = _navy);
      cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(18, y + 16, 34, 5), const Radius.circular(3)), Paint()..color = _lime);
      title.paint(cv, Offset(18, y + 28));
      sub.paint(cv, Offset(18, y + 28 + title.height + 6));
    }));
    gap(20);

    for (final sec in d.sections) {
      if (sec.title.trim().isEmpty && sec.body.trim().isEmpty) continue;
      if (sec.title.trim().isNotEmpty) {
        final h = tp(sec.title.toUpperCase(), 11.5, w: FontWeight.w800, c: _navy);
        blocks.add(_Blk(h.height + 4, (cv, y) {
          cv.drawCircle(Offset(ar ? cw - 4 : 4, y + h.height / 2 + 1), 3.2, Paint()..color = _lime);
          h.paint(cv, Offset(ar ? -14 : 14, y));
        }));
        // title text is shifted to leave room for the dot
      }
      for (final para in sec.body.split('\n')) {
        if (para.trim().isEmpty) {
          gap(6);
          continue;
        }
        final x = tp(para, 12);
        blocks.add(_Blk(x.height, (cv, y) => x.paint(cv, Offset(0, y))));
      }
      gap(14);
      if (d.kind == 'proposal' && sec.title == (ar ? 'نطاق العمل' : 'Scope of work')) {}
    }

    // price table of a proposal
    Invoice? q;
    for (final i in s.allInvoices) {
      if (d.quoteId.isNotEmpty && i.id == d.quoteId) q = i;
    }
    if (d.kind == 'proposal' && q != null) {
      final h = tp(ar ? 'الاستثمار' : 'INVESTMENT', 11.5, w: FontWeight.w800, c: _navy);
      blocks.add(_Blk(h.height + 6, (cv, y) => h.paint(cv, Offset(0, y))));
      for (final l in q.lines) {
        final a = tp(l.name, 11.5, width: cw - 130);
        final b = tp('${money(l.total)} ${q.cur}', 11.5, w: FontWeight.w700, width: 120, align: ar ? TextAlign.left : TextAlign.right);
        final rh = (a.height > b.height ? a.height : b.height) + 14;
        blocks.add(_Blk(rh, (cv, y) {
          cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, y, cw, rh - 4), const Radius.circular(10)), Paint()..color = _soft);
          a.paint(cv, Offset(ar ? cw - 12 - a.width : 12, y + 5));
          b.paint(cv, Offset(ar ? 12 : cw - 12 - 120, y + 5));
        }));
      }
      if (q.discountAmt > 0 || q.taxAmt > 0) {
        final extra = [if (q.discountAmt > 0) '${ar ? 'خصم' : 'Discount'}: -${money(q.discountAmt)}', if (q.taxAmt > 0) '${ar ? 'ضريبة' : 'Tax'}: ${money(q.taxAmt)}'].join('     ');
        final x = tp(extra, 10.5, c: const Color(0xFF6B7480));
        blocks.add(_Blk(x.height + 4, (cv, y) => x.paint(cv, Offset(0, y))));
      }
      final tot = tp('${ar ? 'الإجمالي' : 'TOTAL'}   ${money(q.total)} ${q.cur}', 15, w: FontWeight.w800, c: Colors0.white, width: cw - 32);
      blocks.add(_Blk(tot.height + 22, (cv, y) {
        cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, y + 6, cw, tot.height + 14), const Radius.circular(14)), Paint()..color = _navy);
        tot.paint(cv, Offset(16, y + 13));
      }));
      gap(14);
    }

    // signatures of a contract
    if (d.kind == 'contract') {
      gap(18);
      final l1 = tp(ar ? 'الطرف الأول: ${me.name}' : 'Designer: ${me.name}', 11, w: FontWeight.w600, width: cw / 2 - 20);
      final l2 = tp(ar ? 'الطرف الثاني: ${client.isEmpty ? 'العميل' : client}' : 'Client: ${client.isEmpty ? '________' : client}', 11, w: FontWeight.w600, width: cw / 2 - 20);
      final l3 = tp(ar ? 'التوقيع / التاريخ' : 'Signature / Date', 9.5, c: const Color(0xFF8A929C), width: cw / 2 - 20);
      final l4 = tp(ar ? 'التوقيع / التاريخ' : 'Signature / Date', 9.5, c: const Color(0xFF8A929C), width: cw / 2 - 20);
      blocks.add(_Blk(96, (cv, y) {
        final lp = Paint()..color = _ink..strokeWidth = 0.8;
        final xa = ar ? cw / 2 + 20 : 0.0, xb = ar ? 0.0 : cw / 2 + 20;
        l1.paint(cv, Offset(xa + (ar ? cw / 2 - 20 - l1.width : 0), y));
        l2.paint(cv, Offset(xb + (ar ? cw / 2 - 20 - l2.width : 0), y));
        cv.drawLine(Offset(xa, y + 60), Offset(xa + cw / 2 - 20, y + 60), lp);
        cv.drawLine(Offset(xb, y + 60), Offset(xb + cw / 2 - 20, y + 60), lp);
        l3.paint(cv, Offset(xa + (ar ? cw / 2 - 20 - l3.width : 0), y + 64));
        l4.paint(cv, Offset(xb + (ar ? cw / 2 - 20 - l4.width : 0), y + 64));
      }));
    }

    // footer text with the designer's contact
    final foot = [me.name, me.title, me.phone, me.email].where((e) => e.trim().isNotEmpty).join('   ·   ');

    // paginate
    final pages = <List<(_Blk, double)>>[[]];
    var y = _m;
    for (final b in blocks) {
      if (y + b.h > _h - _m - 24 && pages.last.isNotEmpty) {
        pages.add([]);
        y = _m;
      }
      pages.last.add((b, y));
      y += b.h;
    }

    final doc = pw.Document();
    for (int i = 0; i < pages.length; i++) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec, Rect.fromLTWH(0, 0, _w * _k, _h * _k));
      c.scale(_k);
      c.drawRect(Rect.fromLTWH(0, 0, _w, _h), Paint()..color = Colors0.white);
      c.save();
      c.translate(_m, 0);
      for (final e in pages[i]) {
        e.$1.draw(c, e.$2);
      }
      final f = tp(foot.isEmpty ? '' : '$foot     ${i + 1}/${pages.length}', 9, c: const Color(0xFF8A929C), align: TextAlign.center);
      f.paint(c, Offset(0, _h - _m + 4));
      c.restore();
      final img = await rec.endRecording().toImage((_w * _k).round(), (_h * _k).round());
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final bytes = data!.buffer.asUint8List();
      doc.addPage(pw.Page(pageFormat: const PdfPageFormat(_w, _h), margin: pw.EdgeInsets.zero, build: (ctx) => pw.Image(pw.MemoryImage(bytes), width: _w, height: _h, fit: pw.BoxFit.fill)));
    }
    return doc.save();
  }
}

class Colors0 {
  static const white = Color(0xFFFFFFFF);
}
