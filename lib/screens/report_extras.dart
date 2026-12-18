import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../models.dart';
import '../rates.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'sub_page.dart';

double _conv(double v, String cur) => Rates.convert(v, cur, kCurrency) ?? 0;

/// Profit (income minus expenses) and working hours for one year, shown in Reports.
class ReportExtras extends StatelessWidget {
  final int year;
  const ReportExtras({super.key, required this.year});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    double income = 0, spent = 0;
    final byCat = <String, double>{};
    for (final i in s.allInvoices) {
      if (i.quote || i.spaceId != s.currentSpace) continue;
      for (final p in i.payments) {
        if (p.at.year == year) income += _conv(p.amount, i.cur);
      }
    }
    for (final e in s.allExpenses) {
      if (e.date.year != year) continue;
      final pr = e.projectId.isEmpty ? null : s.project(e.projectId);
      if (pr != null && pr.spaceId != s.currentSpace) continue;
      final v = _conv(e.amount, e.currency.isEmpty ? kCurrency : e.currency);
      spent += v;
      final k = e.category.isEmpty ? 'OTHER' : e.category;
      byCat[k] = (byCat[k] ?? 0) + v;
    }
    // hours from timed work sessions
    final hoursByProject = <String, double>{};
    final hoursByClient = <String, double>{};
    double totalH = 0;
    for (final p in s.projects) {
      double ms = 0;
      for (final t in p.tasks) {
        for (final l in t.log) {
          if (l.length < 2) continue;
          if (DateTime.fromMillisecondsSinceEpoch(l[0]).year != year) continue;
          ms += (l[1] - l[0]).toDouble();
        }
      }
      if (ms <= 0) continue;
      final h = ms / 3600000;
      hoursByProject[p.name] = h;
      final cn = p.clientObj?.name ?? 'No client';
      hoursByClient[cn] = (hoursByClient[cn] ?? 0) + h;
      totalH += h;
    }
    final profit = income - spent;
    final rate = totalH > 0.05 ? income / totalH : 0.0;
    final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final projs = hoursByProject.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final clis = hoursByClient.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    String hh(double h) => h >= 10 ? '${h.toStringAsFixed(0)} h' : '${h.toStringAsFixed(1)} h';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      sectionLabel('PROFIT'),
      SettingRow(
        title: 'Income $year',
        sub: 'Received, in $kCurrency',
        trailing: Pill(money(income), bg: C.limeBright, fg: C.ink),
      ),
      SettingRow(title: 'Expenses $year', sub: 'Everything you spent on work', trailing: Pill(money(spent), bg: C.tealSoft, fg: C.ink)),
      SettingRow(
        title: 'Profit',
        sub: income > 0 ? '${(profit * 100 / income).toStringAsFixed(0)}% of income' : 'Nothing received yet',
        trailing: Pill('${profit < 0 ? '-' : ''}${money(profit.abs())}', bg: profit < 0 ? C.red : C.navy, fg: profit < 0 ? Colors.white : C.limeText),
      ),
      for (final e in cats) SettingRow(title: e.key, sub: 'Expenses', trailing: Pill(money(e.value), bg: C.cream, fg: C.navy)),
      sectionLabel('WORKING HOURS'),
      if (totalH <= 0.05)
        Padding(padding: const EdgeInsetsDirectional.fromSTEB(32, 0, 32, 10), child: Text('Start a timer on a task to see hours here.', style: inter(10.5, color: C.muted)))
      else ...[
        SettingRow(title: 'Total tracked', sub: 'In $year', trailing: Pill(hh(totalH), bg: C.limeBright, fg: C.ink)),
        SettingRow(title: 'Effective rate', sub: 'Income per tracked hour', trailing: Pill('${money(rate)} $kCurrency/h', bg: C.navy, fg: C.limeText)),
        for (final e in clis.take(6)) SettingRow(title: e.key, sub: 'Client', trailing: Pill(hh(e.value), bg: C.tealSoft, fg: C.ink)),
        for (final e in projs.take(6)) SettingRow(title: e.key, sub: 'Project', trailing: Pill(hh(e.value), bg: C.cream, fg: C.navy)),
      ],
    ]);
  }
}
