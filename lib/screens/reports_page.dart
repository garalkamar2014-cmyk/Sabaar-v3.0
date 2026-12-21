import 'dart:math' as math;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../models.dart';
import '../rates.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'sub_page.dart';
import 'report_extras.dart';

/// Income by month, by client and by currency, built from the payments recorded on invoices.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  int year = DateTime.now().year;
  String factor = 'month'; // month | client | project | type | currency
  bool line = false;

  List<Color> get _palette => kNeo
      ? const [Color(0xFFD8FF2A), Color(0xFF3D63FF), Color(0xFFF2F2F0), Color(0xFF8FA3FF), Color(0xFF8A9A1B), Color(0xFF6B6B73), Color(0xFFFF8A7A), Color(0xFFB9E21B)]
      : [C.teal, C.navy, C.limeBright, const Color(0xFFE8A87C), const Color(0xFF8E9AD6), C.tealDeep, const Color(0xFFD97B7B), const Color(0xFFB7C46A)];

  static String _short(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 10000) return '${(v / 1000).toStringAsFixed(0)}k';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
    return v.round().toString();
  }

  Widget _stat(String label, String value, Color bg) => Expanded(
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: inter(9.5, w: FontWeight.w700, color: C.ink)),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(value, style: inter(19, w: FontWeight.w800, color: C.ink))),
            Text(kCurrency, style: inter(9, color: C.ink)),
          ]),
        ),
      );

  /// NEO: one big lime income card, then blue outstanding and a dark overdue tile.
  Widget _neoStats(double income, String outstanding, double overdue) {
    const dark = Color(0xFF15161A);
    Widget tile(String label, String value, Color bg, Color fg, Color sub) => Expanded(
          child: Container(
            height: 150,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(34)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: inter(11.5, w: FontWeight.w600, color: sub)),
              const Spacer(),
              FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(value, style: inter(34, w: FontWeight.w300, color: fg))),
              const SizedBox(height: 2),
              Text(kCurrency, style: inter(10, w: FontWeight.w600, color: sub)),
            ]),
          ),
        );
    return Column(children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(38)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('INCOME', style: inter(12, w: FontWeight.w700, color: const Color(0xFF5B6812)))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: dark, borderRadius: BorderRadius.circular(16)),
              child: Text('$year', style: inter(11, w: FontWeight.w800, color: C.limeBright)),
            ),
          ]),
          const SizedBox(height: 16),
          FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(money(income), style: inter(54, w: FontWeight.w300, color: dark, h: 1.0))),
          const SizedBox(height: 4),
          Text(kCurrency, style: inter(11, w: FontWeight.w700, color: const Color(0xFF5B6812))),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        tile('OUTSTANDING', outstanding, const Color(0xFF3D63FF), Colors.white, Colors.white70),
        const SizedBox(width: 10),
        tile('OVERDUE', money(overdue), const Color(0xFF222225), overdue > 0 ? const Color(0xFFFF8A7A) : Colors.white, const Color(0xFF8D8D95)),
      ]),
    ]);
  }

  Widget _factorCard(Map<String, double> data, double total) {
    final items = (data.entries.where((e) => e.value > 0.0001).toList()..sort((a, b) => b.value.compareTo(a.value)));
    final sum = items.fold(0.0, (a, e) => a + e.value);
    if (items.isEmpty || sum <= 0) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        padding: const EdgeInsets.symmetric(vertical: 30),
        decoration: cardDeco(24),
        child: Center(child: Text('No payments recorded in $year', style: inter(11, color: C.muted))),
      );
    }
    // keep the chart readable: the biggest 6, the rest together
    final shown = items.take(6).toList();
    final rest = items.skip(6).fold(0.0, (a, e) => a + e.value);
    final slices = <MapEntry<String, double>>[...shown, if (rest > 0) MapEntry('OTHER', rest)];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      decoration: cardDeco(24),
      child: Column(children: [
        SizedBox(
          width: 190,
          height: 190,
          child: Stack(alignment: Alignment.center, children: [
            CustomPaint(size: const Size(190, 190), painter: _DonutPainter([for (final e in slices) e.value], _palette)),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text('TOTAL', style: inter(9, w: FontWeight.w700, color: C.muted)),
              Text(money(sum), style: inter(21, w: FontWeight.w800, color: C.ink)),
              Text(kCurrency, style: inter(9, color: C.ink)),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        for (int i = 0; i < slices.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Container(width: 11, height: 11, decoration: BoxDecoration(color: _palette[i % _palette.length], borderRadius: BorderRadius.circular(4))),
              const SizedBox(width: 10),
              Expanded(child: Text(slices[i].key, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(12, w: FontWeight.w600, color: C.ink))),
              Text('${(slices[i].value / sum * 100).round()}%', style: inter(10, color: C.muted)),
              const SizedBox(width: 10),
              Pill(money(slices[i].value), bg: C.limeBright, fg: C.ink, size: 9.5),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final invs = s.invoices;
    double conv(Invoice i, double v) => Rates.convert(v, i.cur, kCurrency) ?? 0;

    final years = <int>{DateTime.now().year};
    final monthly = List<double>.filled(12, 0);
    final byClient = <String, double>{};
    final byProject = <String, double>{};
    final byType = <String, double>{};
    final byCur = <String, double>{};
    final received = <String, double>{};
    var unconverted = 0;
    for (final i in invs) {
      for (final p in i.payments) {
        years.add(p.at.year);
        if (p.at.year != year) continue;
        if (Rates.convert(p.amount, i.cur, kCurrency) == null) unconverted++;
        final v = conv(i, p.amount);
        monthly[p.at.month - 1] += v;
        final name = s.project(i.projectId)?.client ?? '';
        final key = name.isEmpty ? 'NO CLIENT' : name;
        byClient[key] = (byClient[key] ?? 0) + v;
        received[i.cur] = (received[i.cur] ?? 0) + p.amount;
        final pr = s.project(i.projectId);
        final pn = pr?.name ?? 'NO PROJECT';
        byProject[pn] = (byProject[pn] ?? 0) + v;
        byCur[i.cur] = (byCur[i.cur] ?? 0) + v;
        // how much of this payment belongs to fixed-price work, the retainer or hourly work
        final share = <String, double>{};
        var sum = 0.0;
        for (final l in i.lines) {
          final t = l.taskId == null ? null : pr?.task(l.taskId!);
          final isRet = l.retKey != null || l.name.startsWith('MONTHLY RETAINER') || l.name.startsWith('اتفاق شهري');
          final cat = isRet ? 'RETAINER' : ((t != null && t.spentMs > 0 && (pr?.hrOn ?? false)) ? 'HOURLY' : 'FIXED PRICE');
          share[cat] = (share[cat] ?? 0) + l.total;
          sum += l.total;
        }
        if (sum <= 0) {
          byType['FIXED PRICE'] = (byType['FIXED PRICE'] ?? 0) + v;
        } else {
          share.forEach((k, t) => byType[k] = (byType[k] ?? 0) + v * t / sum);
        }
      }
    }
    final owed = <String, double>{};
    var overdueConv = 0.0;
    for (final i in invs) {
      if (i.paid) continue;
      owed[i.cur] = (owed[i.cur] ?? 0) + i.balance;
      if (i.overdueOn(s.today)) overdueConv += conv(i, i.balance);
    }
    final total = monthly.fold(0.0, (a, b) => a + b);
    final maxM = monthly.fold(0.0, (a, b) => a > b ? a : b);
    final sortedYears = years.toList()..sort();
    final curs = {...received.keys, ...owed.keys}.toList()..sort();

    return SubPage(
      title: 'REPORTS',
      sub: s.space.name.toUpperCase(),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            SquareBtn(
              onTap: sortedYears.contains(year - 1) ? () => setState(() => year--) : null,
              child: Icon(Icons.chevron_left_rounded, size: 22, color: sortedYears.contains(year - 1) ? C.fg : C.muted),
            ),
            Expanded(child: Center(child: Text('$year', style: inter(22, w: FontWeight.w800)))),
            SquareBtn(
              onTap: sortedYears.contains(year + 1) ? () => setState(() => year++) : null,
              child: Icon(Icons.chevron_right_rounded, size: 22, color: sortedYears.contains(year + 1) ? C.fg : C.muted),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: kNeo
              ? _neoStats(total, (s.unpaidEstimated ? '≈ ' : '') + money(s.unpaidTotal), overdueConv)
              : Row(children: [
                  _stat('INCOME', money(total), C.limeBright),
                  const SizedBox(width: 10),
                  _stat('OUTSTANDING', (s.unpaidEstimated ? '≈ ' : '') + money(s.unpaidTotal), C.tealSoft),
                  const SizedBox(width: 10),
                  _stat('OVERDUE', money(overdueConv), const Color(0xFFF6D6D2)),
                ]),
        ),
        const SizedBox(height: 18),
        sectionLabel('EARNINGS'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in const [('month', 'MONTH'), ('client', 'CLIENT'), ('project', 'PROJECT'), ('type', 'TYPE'), ('currency', 'CURRENCY')])
              GestureDetector(
                onTap: () => setState(() => factor = f.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(color: factor == f.$1 ? C.selFill : (kNeo ? C.soft : C.tealSoft), borderRadius: BorderRadius.circular(14)),
                  child: Text(f.$2, style: inter(10.5, w: FontWeight.w800, color: factor == f.$1 ? C.onSel : C.ink)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        if (factor == 'month') ...[
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            decoration: cardDeco(24),
            child: total <= 0
                ? Padding(padding: const EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('No payments recorded in $year', style: inter(11, color: C.muted))))
                : Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      for (final o in const [(false, 'BARS'), (true, 'LINE')])
                        GestureDetector(
                          onTap: () => setState(() => line = o.$1),
                          child: Container(
                            margin: const EdgeInsetsDirectional.only(start: 6, end: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(color: line == o.$1 ? C.limeBright : Colors.transparent, borderRadius: BorderRadius.circular(11)),
                            child: Text(o.$2, style: inter(9, w: FontWeight.w800, color: kNeo ? (line == o.$1 ? const Color(0xFF15161A) : C.muted) : C.ink)),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    if (line)
                      SizedBox(
                        height: 170,
                        child: CustomPaint(size: const Size(double.infinity, 170), painter: _LinePainter(monthly, kNeo ? (kNeoLight ? C.teal : C.limeBright) : C.teal, kNeo ? const Color(0xFF15161A) : C.navy, C.muted)),
                      )
                    else
                      SizedBox(
                        height: 170,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          for (int m = 0; m < 12; m++)
                            Expanded(
                              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                                SizedBox(
                                  height: 14,
                                  child: monthly[m] > 0 ? FittedBox(child: Text(_short(monthly[m]), style: inter(8, w: FontWeight.w700, color: kNeo && monthly[m] == maxM ? C.limeInk : C.ink))) : const SizedBox(),
                                ),
                                const SizedBox(height: 3),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  margin: EdgeInsets.symmetric(horizontal: kNeo ? 2 : 2.5),
                                  height: monthly[m] <= 0 ? (kNeo ? 14 : 3) : (kNeo ? 18 : 4) + 112 * monthly[m] / maxM,
                                  decoration: BoxDecoration(
                                    color: kNeo
                                        ? (monthly[m] <= 0 ? C.barDim : (monthly[m] == maxM ? C.limeBright : (kNeoLight ? const Color(0xFFA9C42A) : const Color(0xFF6E7F18))))
                                        : (monthly[m] <= 0 ? C.ink.withOpacity(0.12) : (monthly[m] == maxM ? C.navy : C.teal)),
                                    borderRadius: BorderRadius.circular(kNeo ? 20 : 6),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                FittedBox(child: Text(monthShort[m], style: inter(8, color: C.muted))),
                              ]),
                            ),
                        ]),
                      ),
                    if (line) ...[
                      const SizedBox(height: 6),
                      Row(children: [
                        for (int m = 0; m < 12; m++) Expanded(child: Center(child: FittedBox(child: Text(monthShort[m], style: inter(8, color: C.muted))))),
                      ]),
                    ],
                  ]),
          ),
        ] else
          _factorCard(
            switch (factor) {
              'client' => byClient,
              'project' => byProject,
              'type' => byType,
              _ => byCur,
            },
            total,
          ),
        if (unconverted > 0)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(32, 8, 32, 0),
            child: Text('$unconverted payments could not be converted yet (no exchange rates). Connect to the internet once.', style: inter(9.5, color: C.muted)),
          ),
        const SizedBox(height: 20),
        const SizedBox(height: 14),
        sectionLabel('BY CURRENCY'),
        if (curs.isEmpty)
          Padding(padding: const EdgeInsetsDirectional.fromSTEB(32, 0, 32, 10), child: Text('Nothing yet.', style: inter(10.5, color: C.muted)))
        else
          for (final c in curs)
            SettingRow(
              title: c,
              sub: 'Received in $year  ·  Outstanding now',
              trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Pill(money(received[c] ?? 0), bg: C.limeBright, fg: C.ink),
                const SizedBox(height: 4),
                Pill(money(owed[c] ?? 0), bg: C.tealSoft, fg: C.ink),
              ]),
            ),
        ReportExtras(year: year),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 6, 32, 0),
          child: Text('Income counts the payments you record on invoices, converted at the current rate.', style: inter(9.5, color: C.muted)),
        ),
      ],
    );
  }
}


class _DonutPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  _DonutPainter(this.values, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold(0.0, (a, b) => a + b);
    if (total <= 0) return;
    const stroke = 26.0;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide / 2 - stroke / 2);
    var a = -math.pi / 2;
    final gap = values.length > 1 ? 0.045 : 0.0;
    for (int i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * math.pi;
      canvas.drawArc(
        rect,
        a + gap / 2,
        math.max(0.001, sweep - gap),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = colors[i % colors.length],
      );
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter o) => o.values != values;
}

class _LinePainter extends CustomPainter {
  final List<double> v;
  final Color line;
  final Color dot;
  final Color grid;
  _LinePainter(this.v, this.line, this.dot, this.grid);

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = v.fold(0.0, (a, b) => math.max(a, b));
    if (maxV <= 0) return;
    const top = 14.0, bottom = 6.0;
    final h = size.height - top - bottom;
    final stepX = size.width / 12;
    Offset pt(int i) => Offset(stepX * (i + 0.5), top + h * (1 - v[i] / maxV));
    for (int g = 0; g <= 3; g++) {
      final y = top + h * g / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()..color = grid.withOpacity(0.18)..strokeWidth = 1);
    }
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (int i = 1; i < 12; i++) {
      final p0 = pt(i - 1), p1 = pt(i);
      final mx = (p0.dx + p1.dx) / 2;
      path.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
    }
    final fill = Path.from(path)
      ..lineTo(pt(11).dx, top + h)
      ..lineTo(pt(0).dx, top + h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [line.withOpacity(0.35), line.withOpacity(0)]).createShader(Offset.zero & size),
    );
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round..color = line);
    for (int i = 0; i < 12; i++) {
      if (v[i] <= 0) continue;
      canvas.drawCircle(pt(i), 4.2, Paint()..color = Colors.white);
      canvas.drawCircle(pt(i), 3, Paint()..color = dot);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter o) => o.v != v;
}
