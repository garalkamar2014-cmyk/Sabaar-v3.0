import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../models.dart';
import '../rates.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'sub_page.dart';

/// Income by month, by client and by currency, built from the payments recorded on invoices.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  int year = DateTime.now().year;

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

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final invs = s.invoices;
    double conv(Invoice i, double v) => Rates.convert(v, i.cur, kCurrency) ?? 0;

    final years = <int>{DateTime.now().year};
    final monthly = List<double>.filled(12, 0);
    final byClient = <String, double>{};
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
    final clients = byClient.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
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
              child: Icon(Icons.chevron_left_rounded, size: 22, color: sortedYears.contains(year - 1) ? C.navy : C.muted),
            ),
            Expanded(child: Center(child: Text('$year', style: inter(22, w: FontWeight.w800)))),
            SquareBtn(
              onTap: sortedYears.contains(year + 1) ? () => setState(() => year++) : null,
              child: Icon(Icons.chevron_right_rounded, size: 22, color: sortedYears.contains(year + 1) ? C.navy : C.muted),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            _stat('INCOME', money(total), C.limeBright),
            const SizedBox(width: 10),
            _stat('OUTSTANDING', (s.unpaidEstimated ? '≈ ' : '') + money(s.unpaidTotal), C.tealSoft),
            const SizedBox(width: 10),
            _stat('OVERDUE', money(overdueConv), const Color(0xFFF6D6D2)),
          ]),
        ),
        const SizedBox(height: 18),
        sectionLabel('INCOME BY MONTH'),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 18),
          padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
          decoration: cardDeco(24),
          child: total <= 0
              ? Padding(padding: const EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('No payments recorded in $year', style: inter(11, color: C.muted))))
              : SizedBox(
                  height: 170,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (int m = 0; m < 12; m++)
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          SizedBox(
                            height: 14,
                            child: monthly[m] > 0
                                ? FittedBox(child: Text(_short(monthly[m]), style: inter(8, w: FontWeight.w700, color: C.ink)))
                                : const SizedBox(),
                          ),
                          const SizedBox(height: 3),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            height: monthly[m] <= 0 ? 3 : 4 + 112 * monthly[m] / maxM,
                            decoration: BoxDecoration(
                              color: monthly[m] <= 0 ? C.ink.withOpacity(0.12) : (monthly[m] == maxM ? C.navy : C.teal),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(child: Text(monthShort[m], style: inter(8, color: C.muted))),
                        ]),
                      ),
                  ]),
                ),
        ),
        if (unconverted > 0)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(32, 8, 32, 0),
            child: Text('$unconverted payments could not be converted yet (no exchange rates). Connect to the internet once.', style: inter(9.5, color: C.muted)),
          ),
        const SizedBox(height: 20),
        sectionLabel('INCOME BY CLIENT'),
        if (clients.isEmpty)
          Padding(padding: const EdgeInsetsDirectional.fromSTEB(32, 0, 32, 10), child: Text('Nothing yet.', style: inter(10.5, color: C.muted)))
        else
          for (final e in clients.take(10))
            SettingRow(
              title: e.key,
              sub: total > 0 ? '${(e.value / total * 100).round()}%' : null,
              trailing: Pill('${money(e.value)} $kCurrency', bg: C.limeBright, fg: C.ink),
            ),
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
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 6, 32, 0),
          child: Text('Income counts the payments you record on invoices, converted at the current rate.', style: inter(9.5, color: C.muted)),
        ),
      ],
    );
  }
}
