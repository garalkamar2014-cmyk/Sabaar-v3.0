import 'package:flutter/material.dart' hide Text;
import '../menu.dart';
import '../models.dart';
import '../rates.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'search_page.dart';

const _ink = Color(0xFF15161A);

/// The top of the home screen in the NEO look: greeting, a lime overview card, a week chart and four count tiles.
List<Widget> neoHomeTop(BuildContext context, AppState s) {
  final ar = kLang == 'ar';
  final all = s.allTasks;
  final total = all.length;
  final done = all.where((r) => r.t.done).length;
  final pending = total - done;
  final late = s.tasksOverdue.length;
  final today = s.tasksToday.length;
  final unpaid = s.unpaid;
  final progress = total == 0 ? 0.0 : done / total;
  final hour = DateTime.now().hour;
  final first = s.profile.name.trim().split(RegExp(r'\s+')).first;
  final hello = ar ? (hour < 12 ? 'صباح الخير' : (hour < 18 ? 'أهلاً' : 'مساء الخير')) : (hour < 12 ? 'Good Morning!' : (hour < 18 ? 'Good Afternoon!' : 'Good Evening!'));
  final active = s.projects.where((p) => p.status == PStatus.active).length;

  // money received per day, last 7 days
  final days = [for (int i = 6; i >= 0; i--) s.today.subtract(Duration(days: i))];
  final vals = <double>[];
  for (final d in days) {
    double v = 0;
    for (final inv in s.invoices) {
      if (inv.quote) continue;
      for (final p in inv.payments) {
        if (dayOf(p.at) == dayOf(d)) v += Rates.convert(p.amount, inv.cur, kCurrency) ?? 0;
      }
    }
    vals.add(v);
  }
  final maxV = vals.fold<double>(0, (a, b) => b > a ? b : a);
  final weekTotal = vals.fold<double>(0, (a, b) => a + b);
  const dn = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  const dnAr = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

  Widget bar(String label, String value, double frac) => Expanded(
        child: Column(children: [
          Text(value, style: inter(22, w: FontWeight.w800, color: _ink)),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, style: inter(8.5, w: FontWeight.w600, color: _ink.withOpacity(0.65))),
          const SizedBox(height: 10),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: frac.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, f, __) => Container(
              height: 96,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.bottomCenter,
              decoration: BoxDecoration(color: _ink.withOpacity(0.10), borderRadius: BorderRadius.circular(26)),
              child: Container(height: 22 + 74 * f, decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(26))),
            ),
          ),
        ]),
      );

  Widget chip(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: _ink.withOpacity(0.10), borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: inter(9.5, w: FontWeight.w700, color: _ink)),
      );

  final hero = Container(
    margin: const EdgeInsets.symmetric(horizontal: 18),
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
    decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(38)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(ar ? 'نظرة على الشغل' : 'Work Overview', style: inter(21, w: FontWeight.w700, color: _ink, ls: -0.4))),
        GestureDetector(
          onTap: () => s.setTab(1),
          child: Container(width: 34, height: 34, decoration: const BoxDecoration(color: _ink, shape: BoxShape.circle), child: Icon(Icons.north_east_rounded, size: 17, color: C.limeBright)),
        ),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 6, children: [
        chip('${s.projects.length} ${tr(s.projects.length == 1 ? 'PROJECT' : 'PROJECTS')}'),
        chip('${dPill(s.today)}'),
      ]),
      const SizedBox(height: 18),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        bar(tr('DONE'), '$done', progress),
        bar(tr('PENDING'), '$pending', total == 0 ? 0 : pending / total),
        bar(tr('LATE'), '$late', total == 0 ? 0 : late / total),
        bar(tr('UNPAID'), '${unpaid.length}', s.invoices.isEmpty ? 0 : unpaid.length / s.invoices.length),
      ]),
      const SizedBox(height: 18),
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => LayoutBuilder(builder: (c, cs) {
          final w = (cs.maxWidth * v).clamp(64.0, cs.maxWidth).toDouble();
          return Container(
            height: 34,
            decoration: BoxDecoration(color: _ink.withOpacity(0.12), borderRadius: BorderRadius.circular(17)),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: w,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(17)),
                child: Text('${(v * 100).round()}%  ${tr('COMPLETE')}', style: inter(10, w: FontWeight.w800, color: C.limeBright)),
              ),
            ),
          );
        }),
      ),
    ]),
  );

  // week chart
  final hi = vals.length - 1;
  final chart = Container(
    margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
    decoration: cardDeco(25),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(ar ? 'المقبوض آخر ٧ أيام' : 'Received this week', style: inter(16, w: FontWeight.w300, color: C.ink))),
        Text('${money(weekTotal)} $kCurrency', style: inter(12, w: FontWeight.w800, color: C.limeBright)),
      ]),
      const SizedBox(height: 26),
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (int i = 0; i < 7; i++)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (i == hi && vals[i] > 0)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: FittedBox(child: Text(money(vals[i]), style: inter(9, w: FontWeight.w800, color: _ink))),
                  ),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: maxV <= 0 ? 0.0 : vals[i] / maxV),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, f, __) => Container(
                    height: 34 + 70 * f,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: i == hi ? C.limeBright : C.limeBright.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(ar ? dnAr[days[i].weekday - 1] : dn[days[i].weekday - 1], style: inter(10, w: i == hi ? FontWeight.w800 : FontWeight.w400, color: i == hi ? C.ink : C.muted)),
              ]),
            ),
        ]),
      ),
    ]),
  );

  Widget tile(String label, String big, String cap, Color bg, Color fg, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 150,
            padding: const EdgeInsets.fromLTRB(18, 16, 16, 14),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(32)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(11, w: FontWeight.w500, color: fg))),
                Icon(Icons.north_east_rounded, size: 15, color: fg),
              ]),
              const Spacer(),
              CountUp(int.tryParse(big) ?? 0, style: inter(50, w: FontWeight.w300, color: fg, ls: -2, h: 1)),
              const SizedBox(height: 4),
              Text(cap, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(9.5, color: fg.withOpacity(0.7))),
            ]),
          ),
        ),
      );

  return [
    Padding(
      padding: EdgeInsetsDirectional.fromSTEB(24, MediaQuery.of(context).padding.top + 26, 20, 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ar ? 'أهلاً $first،' : 'Hello $first,', style: inter(12, color: C.muted)),
            const SizedBox(height: 2),
            Text(hello, style: inter(34, w: FontWeight.w300, ls: -1, h: 1.05)),
          ]),
        ),
        const SearchBtn(),
        const SizedBox(width: 10),
        const MeBtn(),
      ]),
    ),
    hero,
    chart,
    Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      child: Row(children: [
        tile(tr('UNPAID INVOICES'), '${unpaid.length}', '${s.unpaidEstimated ? '≈ ' : ''}${money(s.unpaidTotal)} $kCurrency', C.teal, Colors.white, () => s.setTab(2)),
        const SizedBox(width: 12),
        tile(tr('DUE TODAY'), '$today', tr('Tasks today'), Colors.white, _ink, () {}),
      ]),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
      child: Row(children: [
        tile(tr('OVERDUE'), '$late', tr('Tasks late'), const Color(0xFF2B2B30), Colors.white, () {}),
        const SizedBox(width: 12),
        tile(tr('ACTIVE PROJECTS'), '$active', tr('In progress'), const Color(0xFF2B2B30), Colors.white, () => s.setTab(1)),
      ]),
    ),
  ];
}
