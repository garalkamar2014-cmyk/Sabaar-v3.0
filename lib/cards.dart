import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'dialogs.dart';
import 'models.dart';
import 'screens/project_screen.dart';
import 'theme.dart';
import 'widgets.dart';
import 'l10n.dart';

class ProjectCard extends StatelessWidget {
  final Project p;
  final int pending;
  final DateTime today;
  const ProjectCard({super.key, required this.p, required this.pending, required this.today});

  @override
  Widget build(BuildContext context) {
    final due = !dayOf(p.due).isAfter(today) && p.status == PStatus.active;
    final mid = due
        ? Pill('DUE TODAY', bg: C.navy, fg: const Color(0xFFB8D63A))
        : Pill(dPill(p.due), bg: C.limeSoft, fg: C.navy);
    final Pill status = switch (p.status) {
      PStatus.active => Pill('ACTIVE', bg: C.tealSoft, fg: C.ink),
      PStatus.hold => Pill('ON HOLD', bg: C.lime, fg: C.ink),
      PStatus.done => Pill('COMPLETED', bg: C.navy, fg: Colors.white),
    };

    return Pressable(
      scale: 0.98,
      haptic: false,
      onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => ProjectScreen(id: p.id))),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 13),
        decoration: cardDeco(25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(17, w: FontWeight.w700, color: C.ink, ls: -0.2)),
                      const SizedBox(height: 3),
                      Text(p.client.isEmpty ? 'CLIENT NAME' : p.client.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(10, color: C.ink)),
                    ],
                  ),
                ),
                const ArrowBtn(size: 22),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 2, bottom: 4),
                child: Text.rich(TextSpan(style: inter(10, color: C.ink), children: [
                  const TextSpan(text: 'TASKS '),
                  TextSpan(text: '${p.doneCount}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const TextSpan(text: ' / '),
                  TextSpan(text: '${p.tasks.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ])),
              ),
            ),
            ProgressBar(p.progress),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('PENDING\nINVOICES', textAlign: TextAlign.end, style: inter(7.5, w: FontWeight.w700, color: C.ink, h: 1.15)),
                          const SizedBox(width: 6),
                          Container(
                            width: 22,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: pending == 0 ? const Color(0xFF62A898) : C.cream,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text('$pending', style: inter(13, w: FontWeight.w700, color: C.ink)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                mid,
                Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: status)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class InvoiceCard extends StatelessWidget {
  final Invoice inv;
  final Project? project;
  final DateTime today;
  const InvoiceCard({super.key, required this.inv, required this.project, required this.today});

  @override
  Widget build(BuildContext context) {
    final st = invStatus(inv, today);
    final late = inv.overdueOn(today);
    final due = !inv.paid && !inv.quote && !late && !dayOf(inv.due).isAfter(today);
    final left = late
        ? Pill('OVERDUE', bg: C.red, fg: Colors.white)
        : due
            ? Pill('DUE TODAY', bg: C.navy, fg: const Color(0xFFB8D63A))
            : Pill(dPill(inv.due), bg: C.limeSoft, fg: C.navy);
    final name = project?.name ?? '';
    final client = project?.client ?? '';

    return Pressable(
      scale: 0.98,
      haptic: false,
      onTap: () => showInvoicePopup(context, inv.id),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 15),
        decoration: invoiceDeco(25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(17, w: FontWeight.w700, color: C.ink, ls: -0.2)),
                      const SizedBox(height: 3),
                      Text(client.isEmpty ? 'CLIENT NAME' : client.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(10, color: C.ink)),
                    ],
                  ),
                ),
                const ArrowBtn(size: 22),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: left)),
                Pill('${money(inv.partial ? inv.balance : inv.total)} ${inv.cur}', bg: C.lime, fg: C.ink),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Pill(st.label, bg: st.bg, fg: st.fg),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One task row used on the dashboard. [kind]: 0 = today, 1 = upcoming, 2 = overdue.
class TaskRow extends StatelessWidget {
  final TaskRef r;
  final int kind;
  const TaskRow({super.key, required this.r, required this.kind});

  Widget _neo(BuildContext context) {
    const dark = Color(0xFF15161A);
    const coral = Color(0xFFFF8A7A);
    final coralInk = C.coral;
    final label = kind == 0 ? 'DUE TODAY' : dPill(r.t.due);
    final card = kind == 0 ? C.limeBright : (kind == 2 ? C.dangerFill : const Color(0xFF222225));
    final title = kind == 0 ? dark : (kind == 2 ? coralInk : Colors.white);
    final sub = kind == 0 ? const Color(0xFF5B6812) : (kind == 2 && kNeoLight ? const Color(0xFF6C6C74) : const Color(0xFF8D8D95));
    final chipBg = kind == 0 ? dark : (kind == 2 ? coral : const Color(0xFF34343A));
    final chipFg = kind == 0 ? C.limeBright : (kind == 2 ? dark : Colors.white);
    final btnBg = kind == 0 ? dark : (kind == 2 ? coral : C.limeBright);
    final btnFg = kind == 0 ? C.limeBright : dark;
    return Pressable(
      scale: 0.98,
      haptic: false,
      onTap: () => showTaskPopup(context, r.p.id, r.t.id),
      child: Container(
        margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 10),
        padding: const EdgeInsetsDirectional.fromSTEB(22, 14, 12, 14),
        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(34)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.t.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: inter(17, w: FontWeight.w400, color: title, h: 1.15)),
              const SizedBox(height: 4),
              Text(r.p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(11, w: FontWeight.w500, color: sub)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(14)),
                child: Text(label, style: inter(9.5, w: FontWeight.w800, color: chipFg)),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: btnBg, shape: BoxShape.circle),
            child: Icon(Icons.north_east_rounded, size: 22, color: btnFg),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kNeo) return _neo(context);
    final label = kind == 0 ? 'DUE TODAY' : dPill(r.t.due);
    final bg = kind == 2 ? C.navy : (kind == 0 ? C.tealSoft : C.limeSoft);
    final fg = kind == 2 ? const Color(0xFFB8D63A) : (kind == 0 ? C.ink : C.navy);
    return Pressable(
      scale: 0.98,
      haptic: false,
      onTap: () => showTaskPopup(context, r.p.id, r.t.id),
      child: Container(
        height: 49,
        margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 9),
        padding: const EdgeInsetsDirectional.fromSTEB(15, 0, 11, 0),
        decoration: cardDeco(22),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.t.name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(14, w: FontWeight.w300, color: C.ink)),
                  Text(r.p.name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(8.5, w: FontWeight.w700, color: C.ink)),
                ],
              ),
            ),
            Pill(label, bg: bg, fg: fg),
            const SizedBox(width: 10),
            ArrowBtn(bg: C.limeBright, size: 29),
          ],
        ),
      ),
    );
  }
}

/// NEO: a big swipeable invoice card (blue = unpaid, coral = overdue, dark = paid).
class NeoInvCard extends StatelessWidget {
  final Invoice inv;
  final String name;
  final String client;
  final DateTime today;
  const NeoInvCard({super.key, required this.inv, required this.name, required this.client, required this.today});

  @override
  Widget build(BuildContext context) {
    const dark = Color(0xFF15161A);
    final late = inv.overdueOn(today);
    final bg = inv.paid ? const Color(0xFF222225) : (late ? const Color(0xFFFF8A7A) : const Color(0xFF3D63FF));
    final fg = onFill(bg);
    final sub = fg == Colors.white ? Colors.white70 : const Color(0xFF3B3F46);
    final days = today.difference(dayOf(inv.due)).inDays;
    final status = inv.quote
        ? 'QUOTE'
        : inv.paid
            ? 'PAID'
            : late
                ? '${tr('OVERDUE')} $days ${tr(days == 1 ? 'DAY' : 'DAYS')}'
                : days == 0
                    ? tr('DUE TODAY')
                    : tr('DUE ${dPill(inv.due)}');
    return Pressable(
      scale: 0.97,
      haptic: false,
      onTap: () => showInvoicePopup(context, inv.id),
      child: Container(
        width: 262,
        padding: const EdgeInsetsDirectional.fromSTEB(22, 18, 14, 18),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(36)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(16, w: FontWeight.w500, color: fg)),
                const SizedBox(height: 2),
                Text(client.isEmpty ? inv.code : client, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(10.5, w: FontWeight.w500, color: sub)),
              ]),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: inv.paid ? C.limeBright : dark, shape: BoxShape.circle),
              child: Icon(Icons.north_east_rounded, size: 20, color: inv.paid ? dark : Colors.white),
            ),
          ]),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text.rich(TextSpan(children: [
              TextSpan(text: money(inv.partial ? inv.balance : inv.total), style: inter(38, w: FontWeight.w300, color: fg, h: 1.0)),
              TextSpan(text: '  ${inv.cur}', style: inter(11, w: FontWeight.w600, color: sub)),
            ])),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: fg == Colors.white ? Colors.white.withOpacity(0.18) : dark.withOpacity(0.14), borderRadius: BorderRadius.circular(14)),
            child: Text(status, style: inter(9.5, w: FontWeight.w800, color: fg)),
          ),
        ]),
      ),
    );
  }
}

/// Compact invoice tile used in the dashboard grid.
class InvChip extends StatelessWidget {
  final Invoice inv;
  final String name;
  final DateTime today;
  const InvChip({super.key, required this.inv, required this.name, required this.today});

  @override
  Widget build(BuildContext context) {
    final days = today.difference(dayOf(inv.due)).inDays;
    final sub = inv.paid
        ? Text('PAID', style: inter(9, color: C.muted))
        : days > 0
            ? Text.rich(TextSpan(style: inter(9, color: C.red, w: FontWeight.w700), children: [
                const TextSpan(text: 'OVERDUE '),
                TextSpan(text: '$days', style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: days == 1 ? ' DAY' : ' DAYS'),
              ]))
            : days == 0
                ? Text('DUE TODAY', style: inter(9, color: C.muted))
                : Text('DUE ${dPill(inv.due)}', style: inter(9, color: C.muted));
    return Pressable(
      scale: 0.97,
      haptic: false,
      onTap: () => showInvoicePopup(context, inv.id),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 11),
        decoration: invoiceDeco(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(13.5, color: C.ink)),
            const SizedBox(height: 2),
            sub,
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: kNeo ? C.limeBright : Color.alphaBlend(C.lime.withOpacity(0.55), Colors.white), borderRadius: BorderRadius.circular(kNeo ? 15 : 11)),
                    child: FittedBox(
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: money(inv.partial ? inv.balance : inv.total), style: inter(18, w: FontWeight.w500, color: kNeo ? const Color(0xFF15161A) : C.ink)),
                        TextSpan(text: ' ${inv.cur}', style: inter(9, color: kNeo ? const Color(0xFF15161A) : C.ink)),
                      ])),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: kNeo ? const Color(0xFF15161A) : C.navy, borderRadius: BorderRadius.circular(kNeo ? 15 : 11)),
                  child: Icon(Icons.receipt_rounded, size: 17, color: kNeo ? Colors.white : C.cream),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown on the Projects and Invoices pages when a day is picked in the calendar:
/// everything due on that day.
class DayView extends StatelessWidget {
  final DateTime day;
  const DayView({super.key, required this.day});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final projects = s.projects.where((p) => dayOf(p.due) == day).toList();
    final invoices = s.invoices.where((i) => dayOf(i.due) == day).toList();
    Widget title(String t, int n) => Padding(
          padding: const EdgeInsetsDirectional.only(start: 32, bottom: 10, top: 6),
          child: Row(children: [
            Text(t, style: inter(16, w: FontWeight.w800)),
            const SizedBox(width: 8),
            Container(
              constraints: const BoxConstraints(minWidth: 20),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(7)),
              child: Text('$n', style: inter(11, w: FontWeight.w700, color: C.limeText)),
            ),
          ]),
        );
    if (projects.isEmpty && invoices.isEmpty) return const EmptyState();
    var n = 0;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(0, 0, 0, 170),
      children: [
        if (projects.isNotEmpty) title('PROJECTS', projects.length),
        for (final p in projects)
          Reveal(
            index: n++,
            child: SwipeDelete(
              itemKey: 'dp_${p.id}',
              title: 'Move to trash?',
              warn: '"${p.name}" moves to the Trash and is deleted for good after $kTrashDays days.',
              onDelete: () => s.deleteProject(p.id),
              child: ProjectCard(p: p, pending: s.pendingOf(p.id), today: s.today),
            ),
          ),
        if (invoices.isNotEmpty) title('INVOICES', invoices.length),
        for (final i in invoices)
          Reveal(
            index: n++,
            child: SwipeDelete(
              itemKey: 'di_${i.id}',
              title: 'Delete this invoice?',
              warn: 'Invoice ${i.code} will be permanently deleted. This cannot be undone.',
              onDelete: () => s.deleteInvoice(i),
              child: InvoiceCard(inv: i, project: s.project(i.projectId), today: s.today),
            ),
          ),
      ],
    );
  }
}

/// A small card for a project that is on hold. Its tasks stay out of Today and Upcoming until it is active again.
class HoldCard extends StatelessWidget {
  final Project p;
  const HoldCard({super.key, required this.p});

  @override
  Widget build(BuildContext context) {
    final open = p.tasks.where((t) => !t.done).length;
    return Pressable(
      scale: 0.97,
      haptic: false,
      onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => ProjectScreen(id: p.id))),
      child: Container(
        width: 158,
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        decoration: cardDeco(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: C.limeBright.withOpacity(0.18), shape: BoxShape.circle),
                child: Icon(Icons.pause_rounded, size: 14, color: C.limeInk),
              ),
              const Spacer(),
              if (open > 0) Text('$open ${open == 1 ? 'TASK' : 'TASKS'}', style: inter(8.5, w: FontWeight.w700, color: C.muted)),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(13, w: FontWeight.w700, color: C.ink, ls: -0.1)),
              const SizedBox(height: 2),
              Text(p.client.isEmpty ? '—' : p.client, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(9.5, color: C.muted)),
            ]),
          ],
        ),
      ),
    );
  }
}
