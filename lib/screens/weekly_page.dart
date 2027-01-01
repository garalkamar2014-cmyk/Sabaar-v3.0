import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../ai_service.dart';
import '../models.dart';
import '../nudges.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'sub_page.dart';

/// The next 7 days at a glance: tasks, invoices due, project deadlines, plus hints and an optional AI plan.
class WeeklyPage extends StatefulWidget {
  const WeeklyPage({super.key});
  @override
  State<WeeklyPage> createState() => _WeeklyPageState();
}

class _WeeklyPageState extends State<WeeklyPage> {
  String plan = '';
  bool busy = false;
  String err = '';

  Future<void> _suggest(AppState s) async {
    setState(() {
      busy = true;
      err = '';
    });
    final ar = kLang == 'ar';
    final b = StringBuffer();
    final today = s.today;
    for (int i = 0; i < 7; i++) {
      final d = today.add(Duration(days: i));
      for (final p in s.projects) {
        if (p.status == PStatus.hold) continue;
        for (final t in p.tasks) {
          if (!t.done && (i == 0 ? !t.due.isAfter(today) : dayOf(t.due) == d)) b.writeln('${d.year}-${d.month}-${d.day}: task "${t.name}" (${p.name})${t.prio == Prio.urgent ? ' URGENT' : ''}');
        }
      }
      for (final inv in s.allInvoices.where((x) => x.spaceId == s.currentSpace && !x.quote && !x.paid && dayOf(x.due) == d)) {
        b.writeln('${d.year}-${d.month}-${d.day}: invoice ${inv.code} due');
      }
    }
    try {
      final r = await AiService.ask(
        'You are a calm planning assistant for a freelance designer. Make a realistic plan for the coming week from the list. Group by day, put urgent and late work first, keep 3 to 5 short lines per day, suggest which day to send payment reminders. ${ar ? 'Answer in Egyptian Arabic.' : 'Answer in English.'} Plain text, no markdown symbols.',
        b.isEmpty ? 'Nothing is scheduled.' : b.toString(),
        s,
      );
      if (mounted) setState(() => plan = r.trim());
    } on AiException catch (e) {
      if (mounted) setState(() => err = e.message);
    } catch (_) {
      if (mounted) setState(() => err = 'Something went wrong. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = s.today;
    final nudges = Nudges.compute(s);
    const wd = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    return SubPage(
      title: 'WEEKLY PLAN',
      sub: 'NEXT 7 DAYS',
      actions: [
        SquareBtn(bg: C.limeBright, onTap: () => Briefing.speak(s), child: Icon(Icons.volume_up_rounded, size: 21, color: C.navy)),
      ],
      children: [
        if (nudges.isNotEmpty) ...[
          sectionLabel('NEEDS ATTENTION'),
          for (final n in nudges.take(5))
            Container(
              margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 8),
              padding: const EdgeInsets.all(14),
              decoration: cardDeco(20),
              child: Row(children: [
                Icon(Icons.lightbulb_rounded, size: 18, color: C.fg),
                const SizedBox(width: 10),
                Expanded(child: Text(n.text, style: inter(12, color: C.ink, h: 1.3))),
              ]),
            ),
        ],
        for (int i = 0; i < 7; i++) ...[
          Builder(builder: (context) {
            final d = today.add(Duration(days: i));
            final tasks = <(Project, Task)>[];
            for (final p in s.projects) {
              if (p.status == PStatus.hold) continue;
              for (final t in p.tasks) {
                if (!t.done && (i == 0 ? !t.due.isAfter(today) : dayOf(t.due) == d)) tasks.add((p, t));
              }
            }
            final invs = s.allInvoices.where((x) => x.spaceId == s.currentSpace && !x.quote && !x.paid && dayOf(x.due) == d).toList();
            final projs = s.projects.where((p) => p.status != PStatus.done && dayOf(p.due) == d).toList();
            if (tasks.isEmpty && invs.isEmpty && projs.isEmpty) return const SizedBox.shrink();
            return Container(
              margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 10),
              padding: const EdgeInsets.all(16),
              decoration: cardDeco(22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Pill(i == 0 ? 'TODAY' : (i == 1 ? 'TOMORROW' : wd[d.weekday - 1]), bg: i == 0 ? C.navy : C.lime, fg: i == 0 ? C.limeText : C.ink, size: 9),
                  const SizedBox(width: 8),
                  Text(dPill(d), style: inter(10.5, color: C.muted)),
                ]),
                const SizedBox(height: 10),
                for (final e in tasks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Icon(Icons.radio_button_unchecked_rounded, size: 14, color: e.$2.prio == Prio.urgent ? C.red : C.fg),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${e.$2.name}  ·  ${e.$1.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(12.5, color: C.ink))),
                    ]),
                  ),
                for (final inv in invs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Icon(Icons.receipt_long_rounded, size: 14, color: C.fg),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Invoice ${inv.code} due  ·  ${money(inv.balance)} ${inv.cur}', style: inter(12.5, color: C.ink))),
                    ]),
                  ),
                for (final p in projs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Icon(Icons.flag_rounded, size: 14, color: C.fg),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Project deadline  ·  ${p.name}', style: inter(12.5, w: FontWeight.w700, color: C.ink))),
                    ]),
                  ),
              ]),
            );
          }),
        ],
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Pressable(
            onTap: busy ? null : () => _suggest(s),
            child: Container(
              height: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(22)),
              child: busy
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.limeText))
                  : Text('SUGGEST A PLAN WITH AI', style: inter(12.5, w: FontWeight.w800, color: C.limeText)),
            ),
          ),
        ),
        if (err.isNotEmpty) Padding(padding: const EdgeInsetsDirectional.fromSTEB(32, 8, 32, 0), child: Text(err, style: inter(10.5, color: C.red))),
        if (plan.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            padding: const EdgeInsets.all(16),
            decoration: cardDeco(22),
            child: Text(plan, style: inter(12.5, color: C.ink, h: 1.45)),
          ),
      ],
    );
  }
}
