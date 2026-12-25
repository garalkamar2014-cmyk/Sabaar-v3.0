import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show BlendMode, Canvas, Color, ColorFilter, FilterQuality, Offset, Paint, PaintingStyle, RRect, Radius, Rect, TextAlign, TextDirection, TextLeadingDistribution;
import 'package:flutter/painting.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'doc_md.dart';
import 'extras.dart';
import 'models.dart';
import 'theme.dart' show money, kCurrency, kNeo, kNeoLight;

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

class _It {
  final TextPainter t;
  final TextPainter? m;
  final double tx, mx, after;
  double before;
  _It(this.t, this.m, this.tx, this.mx, this.before, this.after);
  double get h => before + t.height + after;
}

class _Blk {
  final double h;
  final void Function(Canvas c, double y) draw;
  _Blk(this.h, this.draw);
}

/// Colours of one document look. [light] follows the classic Sabaar theme (mint, navy, lime on cream);
/// [dark] follows NEO (black pages, one lime, one blue).
class _S {
  final bool dark;
  final Color page, ink, muted, card, rowBg, accent, accentInk, heroBg, heroInk, heroSub, totalBg, totalInk, line, chipBg, chipInk;
  const _S({
    required this.dark,
    required this.page,
    required this.ink,
    required this.muted,
    required this.card,
    required this.rowBg,
    required this.accent,
    required this.accentInk,
    required this.heroBg,
    required this.heroInk,
    required this.heroSub,
    required this.totalBg,
    required this.totalInk,
    required this.line,
    required this.chipBg,
    required this.chipInk,
  });

  static const light = _S(
    dark: false,
    page: Color(0xFFFBFAF5),
    ink: Color(0xFF2F3630),
    muted: Color(0xFF7C8590),
    card: Color(0xFFF1F0E3),
    rowBg: Color(0xFFE6EEE8),
    accent: Color(0xFFA6C93B),
    accentInk: Color(0xFF1D2A4A),
    heroBg: Color(0xFF1D2A4A),
    heroInk: Color(0xFFFFFFFF),
    heroSub: Color(0xFFD8E4A8),
    totalBg: Color(0xFF1D2A4A),
    totalInk: Color(0xFFFFFFFF),
    line: Color(0xFFCBD3C6),
    chipBg: Color(0xFFCCE6DD),
    chipInk: Color(0xFF1D2A4A),
  );

  static const darkLook = _S(
    dark: true,
    page: Color(0xFF0D0D0F),
    ink: Color(0xFFF2F2F0),
    muted: Color(0xFF8D8D95),
    card: Color(0xFF1B1B1E),
    rowBg: Color(0xFF242428),
    accent: Color(0xFFD8FF2A),
    accentInk: Color(0xFF15161A),
    heroBg: Color(0xFFD8FF2A),
    heroInk: Color(0xFF15161A),
    heroSub: Color(0xFF5B6812),
    totalBg: Color(0xFFD8FF2A),
    totalInk: Color(0xFF15161A),
    line: Color(0xFF2E2E33),
    chipBg: Color(0xFF3D63FF),
    chipInk: Color(0xFFFFFFFF),
  );
}

/// A4 pages drawn with Flutter's text engine (correct Arabic shaping), placed in a PDF as images.
/// The look follows the app: classic = mint/navy/lime on cream, NEO = black pages with one lime and one blue.
class DocPdf {
  static const double _w = 595, _h = 842, _m = 44, _k = 3;

  static String fileName(DocItem d) => '${d.kind}-${d.title.replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_')}.pdf';

  static Future<void> share(DocItem d, AppState s) async => Printing.sharePdf(bytes: await build(d, s), filename: fileName(d));

  static Future<Uint8List> build(DocItem d, AppState s) async {
    final ar = d.lang == 'ar';
    final neo = kNeo && !kNeoLight;
    final st = neo ? _S.darkLook : _S.light;
    final family = ar ? 'BalooBhaijaan2' : 'Inter';
    final dir = ar ? TextDirection.rtl : TextDirection.ltr;
    final cw = _w - _m * 2;
    final me = s.profile;
    final p = s.project(d.projectId);
    final client = p?.clientObj?.name ?? '';

    // text laid out to a fixed width (so Arabic lines up to the right) or to its own width ([fill] false)
    TextPainter tp(String t, double size, {FontWeight w = FontWeight.w400, Color? c, double? width, TextAlign? align, bool fill = true}) {
      final x = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: family, fontFamilyFallback: const ['BalooBhaijaan2'], fontSize: size, fontWeight: w, color: c ?? st.ink, height: ar ? 1.55 : 1.42, leadingDistribution: TextLeadingDistribution.even)),
        textDirection: dir,
        textAlign: align ?? TextAlign.start,
      );
      final ww = width ?? cw;
      if (fill) {
        x.layout(minWidth: ww, maxWidth: ww);
      } else {
        x.layout(maxWidth: ww);
      }
      return x;
    }

    // a line with **bold** runs, laid out to a fixed width
    TextPainter tpRich(String t, double size, {FontWeight w = FontWeight.w400, double? width}) {
      final base = TextStyle(fontFamily: family, fontFamilyFallback: const ['BalooBhaijaan2'], fontSize: size, fontWeight: w, color: st.ink, height: ar ? 1.55 : 1.42, leadingDistribution: TextLeadingDistribution.even);
      final x = TextPainter(
        text: TextSpan(children: Md.inline(t, base, base.copyWith(fontWeight: FontWeight.w800))),
        textDirection: dir,
        textAlign: TextAlign.start,
      );
      final ww = width ?? cw;
      x.layout(minWidth: ww, maxWidth: ww);
      return x;
    }

    // x of a box that starts at [left] inside a row of width [rowW]: mirrored for Arabic
    double bx(double left, double boxW, double rowW) => ar ? rowW - left - boxW : left;

    // the designer's drawn signature, if any
    ui.Image? sigImg;
    final sigBytes = me.sigBytes;
    if (sigBytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(sigBytes);
        sigImg = (await codec.getNextFrame()).image;
      } catch (_) {}
    }
    final sigI = sigImg;
    void drawSig(Canvas cv, double x, double bottom, double maxW, double maxH, bool right) {
      if (sigI == null) return;
      final r = sigI.width / sigI.height;
      var dw = maxW, dh = dw / r;
      if (dh > maxH) {
        dh = maxH;
        dw = dh * r;
      }
      final dx = right ? x + maxW - dw : x;
      final paint = Paint()..filterQuality = FilterQuality.high;
      if (neo) paint.colorFilter = ColorFilter.mode(st.accent, BlendMode.srcIn);
      cv.drawImageRect(sigI, Rect.fromLTWH(0, 0, sigI.width.toDouble(), sigI.height.toDouble()), Rect.fromLTWH(dx, bottom - dh, dw, dh), paint);
    }

    final blocks = <_Blk>[];
    void gap(double g) => blocks.add(_Blk(g, (c, y) {}));

    RRect rr(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

    // ───────── quote of this document (price table) and the fee shown in the header
    Invoice? q;
    for (final i in s.allInvoices) {
      if (d.quoteId.isNotEmpty && i.id == d.quoteId) q = i;
    }
    Invoice? feeQuote = q;
    if (feeQuote == null && p != null) {
      for (final i in s.invoicesOf(p.id)) {
        if (i.quote && feeQuote == null) feeQuote = i;
      }
    }
    final isProposal = d.kind == 'proposal';
    final kindLabel = isProposal ? (ar ? 'عرض سعر' : 'PROPOSAL') : (ar ? 'عقد اتفاق' : 'AGREEMENT');
    final dateText = _dateLong(d.at, ar);

    // ───────── header
    if (!neo) {
      final chip = tp(kindLabel, 9.5, w: FontWeight.w800, c: st.accentInk, fill: false, width: 140);
      final who = tp(me.name.toUpperCase(), 9.5, w: FontWeight.w700, c: st.heroSub, fill: false, width: cw / 2);
      final title = tp(d.title, 25, w: FontWeight.w800, c: st.heroInk, width: cw - 44);
      final sub = tp([if (client.isNotEmpty) client, dateText].join('   ·   '), 11, c: st.heroSub, width: cw - 44);
      final heroH = 20 + 24 + 16 + title.height + 6 + sub.height + 22;
      blocks.add(_Blk(heroH, (cv, y) {
        cv.drawRRect(rr(0, y, cw, heroH, 26), Paint()..color = st.heroBg);
        cv.drawCircle(Offset(ar ? 34 : cw - 34, y + 30), 70, Paint()..color = st.accent.withOpacity(0.13));
        cv.drawCircle(Offset(ar ? 90 : cw - 90, y + heroH), 46, Paint()..color = st.chipBg.withOpacity(0.10));
        final cwid = chip.width + 26;
        cv.drawRRect(rr(bx(22, cwid, cw), y + 20, cwid, 24, 12), Paint()..color = st.accent);
        chip.paint(cv, Offset(bx(22, cwid, cw) + 13, y + 20 + (24 - chip.height) / 2));
        who.paint(cv, Offset(ar ? 22 : cw - 22 - who.width, y + 20 + (24 - who.height) / 2));
        title.paint(cv, Offset(22, y + 20 + 24 + 16));
        sub.paint(cv, Offset(22, y + 20 + 24 + 16 + title.height + 6));
      }));
      gap(12);

      // three small cells under the header
      final cells = <(String, String)>[
        (ar ? 'العميل' : 'CLIENT', client.isEmpty ? '—' : client),
        (ar ? 'المشروع' : 'PROJECT', p?.name ?? '—'),
        (ar ? 'التسليم' : 'DELIVERY', p == null ? '—' : _dateLong(p.due, ar)),
      ];
      const cg = 8.0;
      final cwc = (cw - cg * 2) / 3;
      final labs = [for (final c in cells) tp(c.$1, 8.5, w: FontWeight.w700, c: st.muted, width: cwc - 24)];
      final vals = [for (final c in cells) tp(c.$2, 11, w: FontWeight.w700, c: st.ink, width: cwc - 24)];
      var rowH = 0.0;
      for (int i = 0; i < 3; i++) {
        final hh = 14 + labs[i].height + vals[i].height + 14;
        if (hh > rowH) rowH = hh;
      }
      blocks.add(_Blk(rowH, (cv, y) {
        for (int i = 0; i < 3; i++) {
          final x = bx(i * (cwc + cg), cwc, cw);
          cv.drawRRect(rr(x, y, cwc, rowH, 18), Paint()..color = st.card);
          labs[i].paint(cv, Offset(x + 12, y + 14));
          vals[i].paint(cv, Offset(x + 12, y + 14 + labs[i].height));
        }
      }));
      gap(18);
    } else {
      final chip = tp(kindLabel, 9.5, w: FontWeight.w800, c: st.accent, fill: false, width: 140);
      final dt = tp(dateText, 10, c: st.muted, fill: false, width: 200);
      blocks.add(_Blk(30, (cv, y) {
        final cwid = chip.width + 28;
        cv.drawRRect(rr(bx(0, cwid, cw), y, cwid, 26, 13), Paint()
          ..color = st.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
        chip.paint(cv, Offset(bx(0, cwid, cw) + 14, y + (26 - chip.height) / 2));
        dt.paint(cv, Offset(ar ? 0 : cw - dt.width, y + (26 - dt.height) / 2));
      }));
      gap(14);
      final title = tp(d.title, 34, w: FontWeight.w300, c: st.ink, width: cw);
      blocks.add(_Blk(title.height, (cv, y) => title.paint(cv, Offset(0, y))));
      gap(18);

      // big lime card: the fee (or the client when there is no quote yet)
      final label = tp(feeQuote != null ? (isProposal ? (ar ? 'الإجمالي' : 'TOTAL') : (ar ? 'المقابل' : 'FEE')) : (ar ? 'العميل' : 'CLIENT'), 10, w: FontWeight.w800, c: st.heroSub, width: cw - 48);
      final big = tp(feeQuote != null ? '${money(feeQuote.total)} ${feeQuote.cur}' : (client.isEmpty ? (p?.name ?? '') : client), feeQuote != null ? 44 : 32, w: FontWeight.w300, c: st.heroInk, width: cw - 48);
      final metaA = tp(client.isEmpty ? (p?.name ?? '') : client, 10, w: FontWeight.w700, c: st.accent, fill: false, width: cw / 2 - 40);
      final metaB = tp(p == null ? '' : _dateLong(p.due, ar), 10, w: FontWeight.w700, c: st.accent, fill: false, width: cw / 2 - 40);
      final heroH = 24 + label.height + 2 + big.height + 18 + 30 + 22;
      blocks.add(_Blk(heroH, (cv, y) {
        cv.drawRRect(rr(0, y, cw, heroH, 34), Paint()..color = st.heroBg);
        label.paint(cv, Offset(24, y + 24));
        big.paint(cv, Offset(24, y + 24 + label.height + 2));
        final my = y + heroH - 22 - 30;
        var cx = 0.0;
        for (final m in [metaA, metaB]) {
          if (m.width < 1) continue;
          final wd = m.width + 28;
          cv.drawRRect(rr(bx(24 + cx, wd, cw), my, wd, 30, 15), Paint()..color = st.heroInk);
          m.paint(cv, Offset(bx(24 + cx, wd, cw) + 14, my + (30 - m.height) / 2));
          cx += wd + 8;
        }
      }));
      gap(18);
    }

    // ───────── sections
    final maxCard = _h - _m * 2 - 50;
    var no = 0;
    for (final sec in d.sections) {
      if (sec.title.trim().isEmpty && sec.body.trim().isEmpty) continue;
      no++;
      final pad = neo ? 20.0 : 16.0;
      final numW = neo ? 46.0 : 32.0;
      final inner = cw - pad * 2;
      final numT = tp(no.toString().padLeft(2, '0'), neo ? 20 : 10.5, w: neo ? FontWeight.w300 : FontWeight.w800, c: neo ? st.accent : Colors0.white, width: neo ? numW : 26, align: TextAlign.center);
      final titleT = sec.title.trim().isEmpty ? null : tp(neo ? sec.title : sec.title.toUpperCase(), neo ? 17 : 11.5, w: neo ? FontWeight.w300 : FontWeight.w800, c: neo ? st.ink : st.accentInk, width: inner - numW - 6);
      final headH = titleT == null ? 0.0 : (titleT.height > 28 ? titleT.height : 28.0);
      final paras = <_It>[];
      for (final ln in Md.parse(sec.body)) {
        final isList = ln.type >= 3;
        final lvlInd = ln.lvl * 16.0;
        final ind = isList ? lvlInd + 20.0 : 0.0;
        final size = ln.type == 1 ? 14.0 : (ln.type == 2 ? 12.5 : 11.5);
        final x = tpRich(ln.text, size, w: ln.type == 1 || ln.type == 2 ? FontWeight.w800 : FontWeight.w400, width: inner - ind);
        TextPainter? mk;
        if (isList) mk = tp(ln.type == 3 ? '•' : (ar ? '\u2066${ln.n}.\u2069' : '${ln.n}.'), 11.5, w: FontWeight.w800, c: neo ? st.accent : st.accentInk, width: 20);
        paras.add(_It(
          x,
          mk,
          ar ? pad : pad + ind,
          ar ? pad + inner - lvlInd - 20 : pad + lvlInd,
          ln.type == 1 ? 9.0 : (ln.type == 2 ? 6.0 : 0.0),
          isList ? 3.0 : 5.0,
        ));
      }
      // split a very long section over several cards
      final chunks = <List<_It>>[[]];
      var used = pad + headH + 10;
      for (final x in paras) {
        if (chunks.last.isEmpty) x.before = 0;
        if (used + x.h + 4 > maxCard && chunks.last.isNotEmpty) {
          chunks.add([]);
          used = pad;
          x.before = 0;
        }
        chunks.last.add(x);
        used += x.h;
      }
      for (int ci = 0; ci < chunks.length; ci++) {
        final list = chunks[ci];
        final first = ci == 0;
        var bodyH = 0.0;
        for (final x in list) {
          bodyH += x.h;
        }
        final cardH = pad + (first ? headH + 10 : 0) + bodyH + pad - 4;
        blocks.add(_Blk(cardH + 10, (cv, y) {
          cv.drawRRect(rr(0, y, cw, cardH, neo ? 28 : 22), Paint()..color = st.card);
          var yy = y + pad;
          if (first && titleT != null) {
            if (neo) {
              numT.paint(cv, Offset(bx(pad, numW, cw), yy + (headH - numT.height) / 2));
            } else {
              final nx = bx(pad, 26, cw);
              cv.drawCircle(Offset(nx + 13, yy + headH / 2), 13, Paint()..color = st.accentInk);
              numT.paint(cv, Offset(nx, yy + (headH - numT.height) / 2));
            }
            titleT.paint(cv, Offset(bx(pad + numW + 6, inner - numW - 6, cw), yy + (headH - titleT.height) / 2));
            yy += headH + 10;
          }
          for (final x in list) {
            yy += x.before;
            x.t.paint(cv, Offset(x.tx, yy));
            x.m?.paint(cv, Offset(x.mx, yy));
            yy += x.t.height + x.after;
          }
        }));
      }
    }

    // ───────── price table of a proposal
    if (isProposal && q != null) {
      final qq = q!;
      gap(6);
      final h = tp(ar ? 'الاستثمار' : 'INVESTMENT', neo ? 17 : 11.5, w: neo ? FontWeight.w300 : FontWeight.w800, c: neo ? st.ink : st.accentInk, width: cw - 6);
      blocks.add(_Blk(h.height + 8, (cv, y) {
        cv.drawCircle(Offset(ar ? cw - 3 : 3, y + h.height / 2), 3.2, Paint()..color = st.accent);
        h.paint(cv, Offset(ar ? -12 : 12, y));
      }));
      for (final l in qq.lines) {
        final a = tp(l.name, 11.5, width: cw - 24 - 130 - 8);
        final b = tp('${money(l.total)} ${qq.cur}', 11.5, w: FontWeight.w700, c: neo ? st.accent : st.ink, width: 130, align: ar ? TextAlign.left : TextAlign.right);
        final rh = (a.height > b.height ? a.height : b.height) + 16;
        blocks.add(_Blk(rh + 4, (cv, y) {
          cv.drawRRect(rr(0, y, cw, rh, neo ? 22 : 14), Paint()..color = neo ? st.card : st.rowBg);
          a.paint(cv, Offset(ar ? cw - 12 - (cw - 24 - 130 - 8) : 12, y + 8));
          b.paint(cv, Offset(ar ? 12 : cw - 12 - 130, y + 8));
        }));
      }
      if (qq.discountAmt > 0 || qq.taxAmt > 0) {
        final extra = [if (qq.discountAmt > 0) '${ar ? 'خصم' : 'Discount'}: -${money(qq.discountAmt)}', if (qq.taxAmt > 0) '${ar ? 'ضريبة' : 'Tax'}: ${money(qq.taxAmt)}'].join('     ');
        final x = tp(extra, 10.5, c: st.muted, width: cw - 12);
        blocks.add(_Blk(x.height + 6, (cv, y) => x.paint(cv, Offset(6, y + 2))));
      }
      final tl = tp(ar ? 'الإجمالي' : 'TOTAL', 11, w: FontWeight.w800, c: st.totalInk, fill: false, width: 120);
      final ta = tp('${money(qq.total)} ${qq.cur}', neo ? 22 : 16, w: neo ? FontWeight.w300 : FontWeight.w800, c: neo ? st.totalInk : st.accent, fill: false, width: cw - 150);
      final th = (neo ? 30.0 : 22.0) + (ta.height > tl.height ? ta.height : tl.height);
      blocks.add(_Blk(th + 14, (cv, y) {
        cv.drawRRect(rr(0, y + 6, cw, th, neo ? 30 : 18), Paint()..color = st.totalBg);
        final padx = neo ? 24.0 : 18.0;
        tl.paint(cv, Offset(bx(padx, tl.width, cw), y + 6 + (th - tl.height) / 2));
        ta.paint(cv, Offset(ar ? padx : cw - padx - ta.width, y + 6 + (th - ta.height) / 2));
      }));
      gap(10);
    }

    // ───────── closing signature of a proposal
    if (isProposal && sigI != null) {
      gap(8);
      final nm = tp(me.name, 11, w: FontWeight.w700, c: st.ink, width: 220);
      blocks.add(_Blk(96 + nm.height, (cv, y) {
        drawSig(cv, ar ? cw - 180 : 0, y + 70, 180, 60, ar);
        cv.drawLine(Offset(ar ? cw - 220 : 0, y + 76), Offset(ar ? cw : 220, y + 76), Paint()
          ..color = neo ? st.accent : st.accentInk
          ..strokeWidth = 0.9);
        nm.paint(cv, Offset(ar ? cw - 220 : 0, y + 82));
      }));
    }

    // ───────── signatures of a contract
    if (d.kind == 'contract') {
      gap(8);
      final bw = (cw - 12) / 2;
      final names = [
        ar ? 'الطرف الأول: ${me.name}' : 'Designer: ${me.name}',
        ar ? 'الطرف الثاني: ${client.isEmpty ? 'العميل' : client}' : 'Client: ${client.isEmpty ? '________' : client}',
      ];
      final nt = [for (final n in names) tp(n, 11, w: FontWeight.w700, c: st.ink, width: bw - 32)];
      final sg = [for (int i = 0; i < 2; i++) tp(ar ? 'التوقيع / التاريخ' : 'Signature / Date', 9, c: st.muted, width: bw - 32)];
      const boxH = 118.0;
      blocks.add(_Blk(boxH + 6, (cv, y) {
        for (int i = 0; i < 2; i++) {
          final x = bx(i * (bw + 12), bw, cw);
          cv.drawRRect(rr(x, y, bw, boxH, neo ? 26 : 20), Paint()..color = st.card);
          nt[i].paint(cv, Offset(x + 16, y + 14));
          cv.drawLine(Offset(x + 16, y + 84), Offset(x + bw - 16, y + 84), Paint()
            ..color = neo ? st.accent : st.accentInk
            ..strokeWidth = neo ? 1.4 : 0.9);
          sg[i].paint(cv, Offset(x + 16, y + 88));
          if (i == 0) drawSig(cv, x + 16, y + 83, bw - 32, 54, ar);
        }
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
      c.drawRect(Rect.fromLTWH(0, 0, _w, _h), Paint()..color = st.page);
      // page decoration
      if (neo) {
        c.drawCircle(Offset(ar ? 40 : _w - 40, -10), 130, Paint()..color = const Color(0xFF3D63FF).withOpacity(0.16));
        c.drawCircle(Offset(ar ? _w - 30 : 30, _h + 10), 90, Paint()..color = st.accent.withOpacity(0.06));
      } else {
        c.drawCircle(Offset(ar ? 40 : _w - 40, -20), 120, Paint()..color = st.chipBg.withOpacity(0.55));
        c.drawCircle(Offset(ar ? 110 : _w - 110, -6), 38, Paint()..color = st.accent.withOpacity(0.30));
      }
      c.save();
      c.translate(_m, 0);
      for (final e in pages[i]) {
        e.$1.draw(c, e.$2);
      }
      // footer
      c.drawLine(Offset(0, _h - _m - 4), Offset(cw, _h - _m - 4), Paint()
        ..color = st.line
        ..strokeWidth = 0.8);
      final f = tp(foot.isEmpty ? '' : foot, 8.5, c: st.muted, width: cw - 60);
      final pg = tp('${i + 1} / ${pages.length}', 8.5, w: FontWeight.w700, c: neo ? st.accent : st.accentInk, fill: false, width: 60);
      f.paint(c, Offset(ar ? 60 : 0, _h - _m + 4));
      pg.paint(c, Offset(ar ? 0 : cw - pg.width, _h - _m + 4));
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
