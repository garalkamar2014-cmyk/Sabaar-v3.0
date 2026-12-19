import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../cards.dart';
import '../menu.dart';
import 'search_page.dart';
import 'neo_home.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  Widget _badge(String n, Color bg) => Container(
        constraints: const BoxConstraints(minWidth: 24),
        height: 18,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
        child: Text(n, style: inter(12, w: FontWeight.w800, color: C.ink)),
      );

  Widget _title(String t, {int? count}) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 32, bottom: 10, top: 6),
        child: Row(children: [
          Text(t, style: kNeo ? inter(22, w: FontWeight.w300, ls: -0.5) : inter(16, w: FontWeight.w800)),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              constraints: const BoxConstraints(minWidth: 20),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: kNeo ? C.limeBright : C.navy, borderRadius: BorderRadius.circular(9)),
              child: Text('$count', style: inter(11, w: FontWeight.w700, color: kNeo ? C.navy : C.limeText)),
            ),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final all = s.allTasks;
    final total = all.length;
    final done = all.where((r) => r.t.done).length;
    final progress = total == 0 ? 0.0 : done / total;
    final unpaid = s.unpaid;
    final today = s.tasksToday;
    final upcoming = s.tasksUpcoming;
    final late = s.tasksOverdue;
    final overdueInv = s.overdue;
    final invoices = [...s.invoices]..sort((a, b) {
        if (a.paid != b.paid) return a.paid ? 1 : -1;
        return a.due.compareTo(b.due);
      });

    final taskCard = Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 16, 10, 12),
      decoration: cardDeco(25),
      child: Column(
        children: [
          Text('TASKS PROGRESS', style: inter(11.5, color: C.ink)),
          const SizedBox(height: 10),
          Donut(
            size: 116,
            stroke: 20,
            value: progress,
            track: const Color(0xFFF1F2E1),
            fill: C.teal,
            child: Text.rich(TextSpan(children: [
              WidgetSpan(child: CountUp((progress * 100).round(), style: inter(24, w: FontWeight.w800, color: C.ink))),
              TextSpan(text: '%', style: inter(11, w: FontWeight.w700, color: C.ink)),
            ])),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('DONE', style: inter(9, w: FontWeight.w700, color: C.ink)),
              const SizedBox(width: 5),
              _badge('$done', C.teal),
              const SizedBox(width: 12),
              Text('PENDING', style: inter(9, w: FontWeight.w700, color: C.ink)),
              const SizedBox(width: 5),
              _badge('${total - done}', C.cream),
            ],
          ),
        ],
      ),
    );

    final invoiceCard = Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 16, 10, 12),
      decoration: cardDeco(25),
      child: Column(
        children: [
          Text('UNPAID INVOICES', style: inter(11.5, color: C.ink)),
          const SizedBox(height: 10),
          Container(
            width: 78,
            height: 78,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.tealSoft, borderRadius: BorderRadius.circular(27)),
            child: CountUp(unpaid.length, style: inter(50, w: FontWeight.w800, color: C.ink)),
          ),
          const SizedBox(height: 10),
          Text('PENDING INVOICES', style: inter(9.5, w: FontWeight.w700, color: C.ink)),
          const Spacer(),
          Container(
            width: double.infinity,
            height: 29,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.cream, borderRadius: BorderRadius.circular(14)),
            child: FittedBox(
              child: Text.rich(TextSpan(children: [
                if (s.unpaidEstimated) TextSpan(text: '≈ ', style: inter(14, w: FontWeight.w700, color: C.ink)),
                WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: CountUp(s.unpaidTotal, asMoney: true, style: inter(18, w: FontWeight.w700, color: C.ink))),
                TextSpan(text: s.unpaidOther > 0 ? ' $kCurrency  +${s.unpaidOther}' : ' $kCurrency', style: inter(9, color: C.ink)),
              ])),
            ),
          ),
        ],
      ),
    );

    final children = kNeo ? neoHomeTop(context, s) : <Widget>[
      PageHeader(
        title: 'TODAY',
        leading: Container(
          width: 41,
          height: 41,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(14)),
          child: Text(s.today.day.toString().padLeft(2, '0'), style: inter(20, w: FontWeight.w800)),
        ),
        actions: const [SearchBtn(), MeBtn()],
      ),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: SizedBox(
          height: 199,
          child: Row(children: [Expanded(child: taskCard), const SizedBox(width: 11), Expanded(child: invoiceCard)]),
        ),
      ),
      const SizedBox(height: 16),
    ];

    if (s.alerts && (late.isNotEmpty || overdueInv.isNotEmpty)) {
      final parts = <String>[
        if (late.isNotEmpty) '${late.length} OVERDUE ${late.length == 1 ? 'TASK' : 'TASKS'}',
        if (overdueInv.isNotEmpty) '${overdueInv.length} OVERDUE ${overdueInv.length == 1 ? 'INVOICE' : 'INVOICES'}',
      ];
      children.add(Reveal(
        child: Container(
          margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(color: kNeo ? C.dangerFill : C.navy, borderRadius: BorderRadius.circular(kNeo ? 28 : 22)),
          child: Row(children: [
            Icon(Icons.notifications_active_rounded, size: 18, color: kNeo ? const Color(0xFFFF8A7A) : C.limeText),
            const SizedBox(width: 10),
            Expanded(child: Text(parts.map(tr).join('  ·  '), style: inter(11, w: FontWeight.w700, color: kNeo ? const Color(0xFFFF8A7A) : C.limeText))),
          ]),
        ),
      ));
    }

    var n = 0;
    void section(String title, List<TaskRef> list, int kind, String empty) {
      children.add(_title(title, count: list.length));
      if (list.isEmpty) {
        children.add(Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(34, 0, 34, 14),
          child: Text(empty, style: inter(10, w: FontWeight.w400, color: C.muted)),
        ));
        return;
      }
      for (final r in list.take(8)) {
        children.add(Reveal(index: n++, child: TaskRow(r: r, kind: kind)));
      }
      if (list.length > 8) {
        children.add(Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(34, 0, 34, 10),
          child: Text('+ ${list.length - 8} MORE', style: inter(10, w: FontWeight.w700, color: C.muted)),
        ));
      }
      children.add(const SizedBox(height: 6));
    }

    section('TODAY', today, 0, 'Nothing due today.');
    section('UPCOMING', upcoming, 1, 'No upcoming tasks.');
    section('OVERDUE', late, 2, 'Nothing overdue. Nice.');

    children.add(_title('INVOICES', count: invoices.length));
    if (invoices.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(34, 0, 34, 14),
        child: Text('No invoices yet.', style: inter(10, w: FontWeight.w400, color: C.muted)),
      ));
    } else {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 11,
          childAspectRatio: 1.62,
          padding: EdgeInsets.zero,
          children: [
            for (final inv in invoices) InvChip(inv: inv, name: s.project(inv.projectId)?.name ?? '', today: s.today),
          ],
        ),
      ));
    }

    return ListView(padding: const EdgeInsets.only(bottom: 170), children: children);
  }
}
