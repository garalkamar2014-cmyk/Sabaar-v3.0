import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../nav.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'project_extras.dart';

class ProjectScreen extends StatelessWidget {
  final String id;
  final bool isNew;
  const ProjectScreen({super.key, required this.id, this.isNew = false});

  Widget _divider() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        height: 1,
        color: const Color(0xFF8E959B).withOpacity(0.6),
      );

  Widget _section(String t) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(21, 22, 21, 14),
        child: Text(t, style: inter(17, color: C.ink)),
      );

  Widget _xBtn(VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(color: Colors.white.withOpacity(0.75), borderRadius: BorderRadius.circular(8)),
          child: Icon(Icons.close_rounded, size: 15, color: C.navy),
        ),
      );

  Future<void> _addNote(BuildContext context, AppState s, Project p) async {
    final r = await promptText(context, title: 'NEW NOTE', hint: 'Write some notes', maxLines: 6);
    if (r != null && r.trim().isNotEmpty) {
      p.notes.add(r.trim());
      s.touch();
    }
  }

  Future<void> _editNote(BuildContext context, AppState s, Project p, int i) async {
    final r = await promptText(context, title: 'EDIT NOTE', initial: p.notes[i], hint: 'Leave empty to delete this note', maxLines: 6);
    if (r == null) return;
    if (r.trim().isEmpty) {
      p.notes.removeAt(i);
    } else {
      p.notes[i] = r.trim();
    }
    s.touch();
  }

  Widget _taskRow(BuildContext context, AppState s, Project p, Task t) {
    return Container(
                    height: 36,
                    margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 10),
                    padding: const EdgeInsetsDirectional.fromSTEB(13, 0, 7, 0),
                    decoration: cardDeco(18),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            tick();
                            s.toggleTask(p, t);
                          },
                          behavior: HitTestBehavior.opaque,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutBack,
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: t.done ? C.navy : Colors.transparent,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: C.navy, width: 1.6),
                            ),
                            child: AnimatedScale(
                              scale: t.done ? 1 : 0,
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutBack,
                              child: Icon(Icons.check_rounded, size: 12, color: C.cream),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // name + date: the whole area opens the task popup
                        Expanded(
                          child: GestureDetector(
                            onTap: () => showTaskPopup(context, p.id, t.id, canOpenProject: false),
                            behavior: HitTestBehavior.opaque,
                            child: SizedBox(
                              height: 42,
                              child: Row(children: [
                                Expanded(
                                  child: Text(
                                    t.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: inter(12.5, color: C.ink, deco: t.done ? TextDecoration.lineThrough : null),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (p.hrOn && t.elapsedMs > 0) ...[
                                  Pill(
                                    '${t.running ? '● ' : ''}${(t.elapsedMs ~/ 3600000)}h ${((t.elapsedMs ~/ 60000) % 60).toString().padLeft(2, '0')}m',
                                    bg: t.running ? C.limeBright : C.tealSoft,
                                    fg: C.navy,
                                    size: 9,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Pill(dPill(t.due), bg: const Color(0xFF7FD6C2), fg: C.navy, size: 9),
                              ]),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _xBtn(() async {
                          final ok = await confirmPopup(
                            context,
                            'Delete this task?',
                            'DELETE',
                            warn: 'This will permanently remove "${t.name}" from the project.',
                          );
                          if (ok && context.mounted) s.deleteTask(p, t);
                        }),
                      ],
                    ),
                  );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.project(id);
    if (p == null || p.trashed) {
      return Scaffold(body: AppBackground(child: const EmptyState()));
    }
    final invs = s.invoicesOf(p.id);
    final top = MediaQuery.of(context).padding.top;
    final Pill status = switch (p.status) {
      PStatus.active => Pill('ACTIVE', bg: C.tealSoft, fg: C.navy, size: 11, hPad: 15),
      PStatus.hold => Pill('ON HOLD', bg: C.lime, fg: C.navy, size: 11, hPad: 15),
      PStatus.done => Pill('COMPLETED', bg: C.navy, fg: Colors.white, size: 11, hPad: 15),
    };

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: AppBackground(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.only(bottom: 190),
              children: [
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(21, top + 28, 24, 22),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: () async {
                                final r = await promptText(context, title: 'PROJECT NAME', initial: p.name);
                                if (r != null && r.trim().isNotEmpty) {
                                  p.name = r.trim();
                                  s.touch();
                                }
                              },
                              child: Text(p.name.toUpperCase(), style: inter(26, w: FontWeight.w800, h: 1.08, ls: -0.4)),
                            ),
                            const SizedBox(height: 10),
                            GestureDetector(
                              onTap: () => promptClient(context, p),
                              child: Text(p.client.isEmpty ? 'CLIENT NAME' : p.client.toUpperCase(), style: inter(11, color: C.ink)),
                            ),
                            const SizedBox(height: 14),
                            GestureDetector(
                              onTap: p.status == PStatus.done ? null : () => s.toggleHold(p),
                              child: status,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Donut(
                        size: 89,
                        stroke: 13,
                        value: p.progress,
                        track: C.navy,
                        fill: C.lime,
                        child: Text.rich(TextSpan(children: [
                          TextSpan(text: '${(p.progress * 100).round()}', style: inter(24, w: FontWeight.w800, color: C.ink)),
                          TextSpan(text: '%', style: inter(9, w: FontWeight.w700, color: C.ink)),
                        ])),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
                  child: Row(children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => showRetainerPopup(context, p.id),
                        child: Container(
                          padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 12, 11),
                          decoration: cardDeco(18),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('MONTHLY RETAINER', maxLines: 1, style: inter(9.5, w: FontWeight.w700, color: C.ink)),
                            const SizedBox(height: 7),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Pill(
                                p.retOn ? '${money(p.retAmount)} ${p.retCurrency} / MONTH' : 'OFF',
                                bg: p.retOn ? C.lime : C.tealSoft,
                                fg: C.ink,
                                size: 9,
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => showHourlyPopup(context, p.id),
                        child: Container(
                          padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 12, 11),
                          decoration: cardDeco(18),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('HOURLY RATE', maxLines: 1, style: inter(9.5, w: FontWeight.w700, color: C.ink)),
                            const SizedBox(height: 7),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Pill(
                                p.hrOn ? '${money(p.hrRate)} ${p.hrCurrency} / H' : 'OFF',
                                bg: p.hrOn ? C.lime : C.tealSoft,
                                fg: C.ink,
                                size: 9,
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
                ProjectStatCards(p: p),
                _divider(),
                _section('TASKS'),
                for (int ti = 0; ti < p.tasks.length; ti++)
                  Reveal(
                    index: ti,
                    child: _taskRow(context, s, p, p.tasks[ti]),
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(26, 2, 20, 18),
                  child: Row(children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        final t = s.addTask(p);
                        showTaskPopup(context, p.id, t.id, canOpenProject: false);
                      },
                      child: Text('+ ADD TASK', style: inter(12.5, w: FontWeight.w700, color: C.ink)),
                    ),
                    if (p.retOn) ...[
                      const SizedBox(width: 22),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          final t = s.addTask(p);
                          t.extra = true;
                          s.touch();
                          showTaskPopup(context, p.id, t.id, canOpenProject: false);
                        },
                        child: Text('+ ADD PAID TASK', style: inter(12.5, w: FontWeight.w700, color: C.ink)),
                      ),
                    ],
                  ]),
                ),
                _divider(),
                _section('NOTES'),
                if (p.notes.isEmpty)
                  GestureDetector(
                    onTap: () => _addNote(context, s, p),
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 18, 18),
                      decoration: BoxDecoration(color: const Color(0xD9D9D9D9), borderRadius: BorderRadius.circular(24)),
                      child: Text('Write some notes', style: inter(13, color: C.ink.withOpacity(0.6))),
                    ),
                  ),
                // notes sit three side by side
                for (int row = 0; row * 3 < p.notes.length; row++)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 8),
                    child: Row(children: [
                      for (int j = 0; j < 3; j++) ...[
                        if (j > 0) const SizedBox(width: 8),
                        Expanded(
                          child: row * 3 + j < p.notes.length
                              ? GestureDetector(
                                  onTap: () => _editNote(context, s, p, row * 3 + j),
                                  child: Container(
                                    height: 104,
                                    decoration: BoxDecoration(color: const Color(0xD9D9D9D9), borderRadius: BorderRadius.circular(18)),
                                    child: Stack(children: [
                                      Positioned.fill(
                                        child: Padding(
                                          padding: const EdgeInsetsDirectional.fromSTEB(11, 11, 11, 9),
                                          child: Align(
                                            alignment: AlignmentDirectional.topStart,
                                            child: Text(p.notes[row * 3 + j], maxLines: 5, overflow: TextOverflow.ellipsis, style: inter(11, color: C.ink, h: 1.3)),
                                          ),
                                        ),
                                      ),
                                      PositionedDirectional(
                                        top: 5,
                                        end: 5,
                                        child: _xBtn(() async {
                                          final idx = row * 3 + j;
                                          final ok = await confirmPopup(
                                            context,
                                            'Delete this note?',
                                            'DELETE',
                                            warn: 'This note will be permanently deleted.',
                                          );
                                          if (ok && context.mounted && idx < p.notes.length) {
                                            p.notes.removeAt(idx);
                                            s.touch();
                                          }
                                        }),
                                      ),
                                    ]),
                                  ),
                                )
                              : const SizedBox(),
                        ),
                      ],
                    ]),
                  ),
                GestureDetector(
                  onTap: () => _addNote(context, s, p),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(26, 6, 20, 18),
                    child: Text('+ ADD NOTES', style: inter(12.5, w: FontWeight.w700, color: C.ink)),
                  ),
                ),
                _divider(),
                _section('FILES & LINKS'),
                ProjectFiles(p: p),
                _divider(),
                _section('INVOICE'),
                for (final inv in invs)
                  GestureDetector(
                    onTap: () => showInvoicePopup(context, inv.id),
                    child: Container(
                      margin: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 12),
                      padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 12, 14),
                      decoration: BoxDecoration(color: const Color(0xD9D9D9D9), borderRadius: BorderRadius.circular(22)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(TextSpan(style: inter(11, color: C.ink), children: [
                                  const TextSpan(text: 'INVOICE NUMBER: ', style: TextStyle(fontWeight: FontWeight.w700)),
                                  TextSpan(text: inv.code),
                                ])),
                                const SizedBox(height: 8),
                                Row(children: [
                                  Pill(invStatus(inv, s.today).label, bg: invStatus(inv, s.today).bg, fg: invStatus(inv, s.today).fg, size: 10, hPad: 24),
                                  const SizedBox(width: 14),
                                  Pill(dPill(inv.due), bg: C.lime, fg: C.ink, size: 10),
                                ]),
                              ],
                            ),
                          ),
                          _xBtn(() async {
                            final ok = await confirmPopup(
                              context,
                              'Delete this invoice?',
                              'DELETE',
                              warn: 'Invoice ${inv.code} will be permanently deleted. Its tasks go back to "not invoiced".',
                            );
                            if (ok && context.mounted) s.deleteInvoice(inv);
                          }),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 20, 0),
                  child: Row(
                    children: [
                      ActionTile(
                        label: 'ADD\nTASK',
                        icon: Icons.note_add_rounded,
                        onTap: () {
                          final t = s.addTask(p);
                          showTaskPopup(context, p.id, t.id, canOpenProject: false);
                        },
                      ),
                      const SizedBox(width: 10),
                      ActionTile(
                        label: 'CREATE\nINVOICE',
                        icon: Icons.receipt_long_rounded,
                        onTap: () {
                          final inv = s.newInvoice(p);
                          if (inv == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Nothing left to invoice.')),
                            );
                            return;
                          }
                          showInvoicePopup(context, inv.id, edit: true);
                        },
                      ),
                      const SizedBox(width: 10),
                      ActionTile(
                        label: 'CANCEL\nPROJECT',
                        icon: Icons.close_rounded,
                        bg: const Color(0xFFFDECEA),
                        fg: C.red,
                        iconColor: C.red,
                        onTap: () async {
                          final ok = await confirmPopup(
                            context,
                            'Cancel this project?',
                            'CANCEL PROJECT',
                            warn: 'The project moves to the Trash and is deleted for good after $kTrashDays days.',
                          );
                          if (ok && context.mounted) {
                            thud();
                            s.deleteProject(p.id);
                            Navigator.of(context).pop();
                          }
                        },
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final q = s.newQuote(p);
                    showInvoicePopup(context, q.id, edit: true);
                  },
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(26, 16, 20, 0),
                    child: Text('+ NEW QUOTE', style: inter(12.5, w: FontWeight.w700, color: C.ink)),
                  ),
                ),
                const SizedBox(height: 18),
                _divider(),
                _section('DOCUMENTS'),
                ProjectDocsRow(p: p),
              ],
            ),
            Positioned.fill(
              child: NavLayer(
                index: 1,
                onTab: (i) {
                  s.setTab(i);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
