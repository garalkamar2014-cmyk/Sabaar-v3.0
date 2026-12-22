import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute, CupertinoTheme, CupertinoThemeData, CupertinoTextThemeData, CupertinoDatePicker, CupertinoDatePickerMode;
import 'messages.dart';
import 'dart:ui';
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'pdf_service.dart';
import 'docs_service.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io' show File;
import 'screens/project_screen.dart';
import 'theme.dart';
import 'widgets.dart';
import 'l10n.dart';

// ───────────────────────── Popup shell: white card on a blurred backdrop ─────────────────────────
Future<T?> showPopup<T>(BuildContext context, WidgetBuilder builder) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'close',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 180),
    transitionBuilder: (c, a, _, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween<double>(begin: 0.93, end: 1).animate(curved), child: child),
      );
    },
    pageBuilder: (c, _, __) {
      final mq = MediaQuery.of(c);
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: GestureDetector(
          onTap: () => Navigator.of(c).pop(),
          child: Container(
            color: kDark ? const Color(0x33FFFFFF) : const Color(0x331D2A4A),
            alignment: Alignment.center,
            padding: const EdgeInsets.fromLTRB(14, 28, 14, 28) + mq.viewInsets,
            child: GestureDetector(
              onTap: () {},
              child: Material(
                color: C.popup,
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: mq.size.height - 70 - mq.viewInsets.bottom),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: builder(c),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class PBtn extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  final bool primary;
  final bool danger;
  const PBtn(this.text, this.onTap, {super.key, this.primary = false, this.danger = false});
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: danger ? C.red : (primary ? C.selFill : C.popupCell),
            borderRadius: BorderRadius.circular(kNeo ? 21 : 17),
          ),
          child: Text(text, style: inter(11, w: FontWeight.w700, color: danger ? Colors.white : (primary ? C.onSel : C.popupInk))),
        ),
      );
}

Widget _label(String t) => Text(t, style: inter(12, color: C.popupInk));

Widget popupLabel(String t) => _label(t);

// ───────────────────────── Swipe-to-delete wrapper ─────────────────────────
class SwipeDelete extends StatelessWidget {
  final String itemKey;
  final String title;
  final String warn;
  final VoidCallback onDelete;
  final Widget child;
  final double radius;
  final bool enabled;
  final String? blockedMessage;
  const SwipeDelete({
    super.key,
    required this.itemKey,
    required this.title,
    required this.warn,
    required this.onDelete,
    required this.child,
    this.radius = 25,
    this.enabled = true,
    this.blockedMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 14),
      child: Dismissible(
        key: ValueKey(itemKey),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) async {
          if (!enabled) {
            if (blockedMessage != null) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(blockedMessage!)));
            }
            return false;
          }
          return confirmPopup(context, title, 'DELETE', warn: warn);
        },
        onDismissed: (_) {
          thud();
          onDelete();
        },
        background: Container(
          alignment: AlignmentDirectional.centerEnd,
          padding: const EdgeInsetsDirectional.only(end: 26),
          decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(radius)),
          child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 28),
        ),
        child: child,
      ),
    );
  }
}

// ───────────────────────── Prompts ─────────────────────────
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  int maxLines = 1,
  TextInputType? keyboard,
}) {
  final c = TextEditingController(text: initial);
  return showPopup<String>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 16),
        TField(controller: c, hint: hint, maxLines: maxLines, keyboard: keyboard),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx))),
          const SizedBox(width: 8),
          Expanded(child: PBtn('SAVE', () => Navigator.pop(ctx, c.text), primary: true)),
        ]),
      ],
    ),
  );
}

/// Warning confirmation. `warn` is shown in a red box.
Future<bool> confirmPopup(BuildContext context, String title, String yes, {String warn = ''}) async {
  final r = await showPopup<bool>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: C.dangerFill, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.warning_amber_rounded, color: C.red, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: inter(18, w: FontWeight.w700, h: 1.2))),
        ]),
        if (warn.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: C.dangerFill, borderRadius: BorderRadius.circular(14)),
            child: Text(warn, style: inter(12, color: const Color(0xFF9B2C26), h: 1.35)),
          ),
        ],
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: PBtn('KEEP IT', () => Navigator.pop(ctx, false))),
          const SizedBox(width: 8),
          Expanded(child: PBtn(yes, () => Navigator.pop(ctx, true), danger: true)),
        ]),
      ],
    ),
  );
  return r ?? false;
}

/// Create or edit a client. Returns the saved client, or null when cancelled.
Future<Client?> showClientForm(BuildContext context, {Client? edit}) {
  final s = context.read<AppState>();
  final n = TextEditingController(text: edit?.name ?? '');
  final e = TextEditingController(text: edit?.email ?? '');
  final c = TextEditingController(text: edit?.city ?? '');
  final t = TextEditingController(text: edit?.phone ?? '');
  return showPopup<Client>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(edit == null ? 'NEW CLIENT' : 'EDIT CLIENT', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        TField(controller: n, hint: 'Client name'),
        const SizedBox(height: 10),
        TField(controller: e, hint: 'Email', keyboard: TextInputType.emailAddress),
        const SizedBox(height: 10),
        TField(controller: c, hint: 'City, Country'),
        const SizedBox(height: 10),
        TField(controller: t, hint: '+XXX XX XXX XXXX', keyboard: TextInputType.phone),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx))),
          const SizedBox(width: 8),
          Expanded(
            child: PBtn('SAVE', () {
              if (n.text.trim().isEmpty) return;
              Client r;
              if (edit == null) {
                r = s.addClient(n.text.trim(), email: e.text.trim(), phone: t.text.trim(), city: c.text.trim());
              } else {
                edit.name = n.text.trim();
                edit.email = e.text.trim();
                edit.city = c.text.trim();
                edit.phone = t.text.trim();
                s.touch();
                r = edit;
              }
              Navigator.pop(ctx, r);
            }, primary: true),
          ),
        ]),
      ],
    ),
  );
}

/// Pick the client of a project (or create a new one).
Future<void> promptClient(BuildContext context, Project p) async {
  final s = context.read<AppState>();
  final r = await showPopup<String>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('CLIENT', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        for (final c in s.clients)
          GestureDetector(
            onTap: () => Navigator.pop(ctx, c.id),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: c.id == p.clientId ? C.tealSoft.withOpacity(0.55) : C.popupCell,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(c.name.toUpperCase(), style: inter(12, w: FontWeight.w700, color: C.popupInk)),
            ),
          ),
        if (s.clients.isNotEmpty) const SizedBox(height: 6),
        Row(children: [
          Expanded(child: PBtn('NO CLIENT', () => Navigator.pop(ctx, ''))),
          const SizedBox(width: 8),
          Expanded(child: PBtn('+ NEW CLIENT', () => Navigator.pop(ctx, '__new__'), primary: true)),
        ]),
      ],
    ),
  );
  if (r == null || !context.mounted) return;
  if (r == '__new__') {
    final c = await showClientForm(context);
    if (c != null) {
      p.clientId = c.id;
      s.touch();
    }
    return;
  }
  p.clientId = r;
  s.touch();
}

Future<void> showSpaceDialog(BuildContext context) {
  final s = context.read<AppState>();
  final n = TextEditingController();
  return showPopup<void>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('NEW SPACE', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        TField(controller: n, hint: 'Space name'),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx))),
          const SizedBox(width: 8),
          Expanded(
            child: PBtn('CREATE', () {
              if (n.text.trim().isNotEmpty) s.addSpace(n.text.trim(), s.themeIdx < 0 ? 0 : s.themeIdx);
              Navigator.pop(ctx);
            }, primary: true),
          ),
        ]),
      ],
    ),
  );
}

Future<void> showThemePicker(BuildContext context) {
  final s = context.read<AppState>();
  return showPopup<void>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('THEME', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 4),
        Text('Colors apply to the whole app', style: inter(11, color: C.muted)),
        const SizedBox(height: 14),
        for (int i = 0; i < kPalettes.length; i++)
          GestureDetector(
            onTap: () {
              s.setTheme(i);
              Navigator.pop(ctx);
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: C.popupCell,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: s.themeIdx == i ? C.fg : Colors.transparent, width: 1.5),
              ),
              child: Row(children: [
                Expanded(child: Text(kPalettes[i].name, style: inter(12, w: FontWeight.w700, color: C.popupInk))),
                for (final c in [kPalettes[i].navy, kPalettes[i].teal, kPalettes[i].lime, kPalettes[i].hdr1])
                  Container(
                    width: 22,
                    height: 22,
                    margin: const EdgeInsetsDirectional.only(start: 6),
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8)),
                  ),
              ]),
            ),
          ),
      ],
    ),
  );
}

Future<Project?> pickProject(BuildContext context) {
  final s = context.read<AppState>();
  return showPopup<Project>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PICK A PROJECT', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        for (final p in s.projects)
          GestureDetector(
            onTap: () => Navigator.pop(ctx, p),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(14)),
              child: Text(p.name.toUpperCase(), style: inter(12, w: FontWeight.w700, color: C.popupInk)),
            ),
          ),
      ],
    ),
  );
}

// ───────────────────────── Date picker ─────────────────────────
Future<DateTime?> pickDate(BuildContext context, DateTime initial) =>
    showPopup<DateTime>(context, (ctx) => _DatePanel(initial: initial));

/// Calendar with two dots under each day: teal = a project is due, lime = an invoice is due.
/// Tapping a day shows only what is due on that day (see AppState.filterDay).
Future<void> showCalendarPopup(BuildContext context) async {
  final s = context.read<AppState>();
  final projectDays = <DateTime>{for (final p in s.projects) dayOf(p.due)};
  final invoiceDays = <DateTime>{for (final i in s.invoices) dayOf(i.due)};
  final d = await showPopup<DateTime>(
    context,
    (ctx) => _DatePanel(
      initial: s.filterDay ?? s.today,
      selected: s.filterDay,
      title: 'CALENDAR',
      projectDays: projectDays,
      invoiceDays: invoiceDays,
    ),
  );
  if (d != null) s.setFilterDay(dayOf(d));
}

class _DatePanel extends StatefulWidget {
  final DateTime initial;
  final DateTime? selected;
  final String title;
  final Set<DateTime>? projectDays;
  final Set<DateTime>? invoiceDays;
  const _DatePanel({required this.initial, this.selected, this.title = 'SELECT DATE', this.projectDays, this.invoiceDays});
  bool get withDots => projectDays != null;
  @override
  State<_DatePanel> createState() => _DatePanelState();
}

class _DatePanelState extends State<_DatePanel> {
  late int month = widget.initial.month;
  late int year = widget.initial.year;
  int mode = 0; // 0 days, 1 months, 2 years

  /// Month and year choices as a grid of pills, shown in place of the days.
  Widget _grid(List<String> items, int selected, void Function(int) onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (int i = 0; i < items.length; i++)
          LayoutBuilder(builder: (_, __) {
            final on = i == selected;
            return GestureDetector(
              onTap: () {
                tick();
                onPick(i);
              },
              child: Container(
                width: (MediaQuery.of(context).size.width - 28 - 44 - 16) / 3 - 0.5,
                height: kNeo ? 54 : 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: on ? C.selFill : C.popupCell, borderRadius: BorderRadius.circular(kNeo ? 27 : 16)),
                child: Text(items[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(kNeo ? 13 : 12, w: on ? FontWeight.w700 : (kNeo ? FontWeight.w300 : FontWeight.w600), color: on ? C.onSel : C.popupInk)),
              ),
            );
          }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = (DateTime(year, month, 1).weekday + 1) % 7;
    final days = DateUtils.getDaysInMonth(year, month);
    final rows = ((first + days) / 7).ceil();
    const wd = ['SAT', 'SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI'];
    final y0 = DateTime.now().year - 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: inter(24, w: FontWeight.w300)),
        const SizedBox(height: 18),
        Row(children: [
          GestureDetector(
            onTap: () {
              tick();
              setState(() => mode = mode == 1 ? 0 : 1);
            },
            child: Pill(monthFull[month - 1], bg: mode == 1 ? C.selFill : C.dark, fg: mode == 1 ? C.onSel : Colors.white, size: 11, hPad: 22),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () {
              tick();
              setState(() => mode = mode == 2 ? 0 : 2);
            },
            child: Pill('$year', bg: mode == 2 ? C.selFill : C.lime, fg: mode == 2 ? C.onSel : C.navy, size: 11, hPad: 28),
          ),
        ]),
        const SizedBox(height: 18),
        if (mode == 1)
          _grid([for (int i = 0; i < 12; i++) monthFull[i]], month - 1, (i) => setState(() {
                month = i + 1;
                mode = 0;
              }))
        else if (mode == 2)
          _grid([for (int i = 0; i < 9; i++) '${y0 + i}'], year - y0, (i) => setState(() {
                year = y0 + i;
                mode = 0;
              }))
        else ...[
        Row(children: [
          for (final d in wd) Expanded(child: Center(child: Text(d, style: inter(11, w: FontWeight.w300, color: C.popupInk)))),
        ]),
        const SizedBox(height: 8),
        Container(height: 1, color: C.popupInk.withOpacity(0.25)),
        const SizedBox(height: 10),
        for (int r = 0; r < rows; r++)
          Row(children: [
            for (int c = 0; c < 7; c++) Expanded(child: _cell(r * 7 + c - first + 1, days)),
          ]),
        ],
        if (widget.withDots) ...[
          const SizedBox(height: 14),
          Container(height: 1, color: C.popupInk.withOpacity(0.25)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: C.teal, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text('PROJECTS', style: inter(9.5, w: FontWeight.w700, color: C.popupInk)),
            const SizedBox(width: 20),
            Container(width: 8, height: 8, decoration: BoxDecoration(color: C.lime, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text('INVOICES', style: inter(9.5, w: FontWeight.w700, color: C.popupInk)),
          ]),
        ],
      ],
    );
  }

  Widget _cell(int n, int days) {
    final h = widget.withDots ? 42.0 : 32.0;
    if (n < 1 || n > days) return SizedBox(height: h);
    final date = DateTime(year, month, n);
    final pick = widget.selected ?? (widget.withDots ? null : widget.initial);
    final sel = pick != null && pick.year == year && pick.month == month && pick.day == n;
    final now = DateTime.now();
    final isToday = now.year == year && now.month == month && now.day == n;
    final hasP = widget.projectDays?.contains(date) ?? false;
    final hasI = widget.invoiceDays?.contains(date) ?? false;
    return GestureDetector(
      onTap: () {
        tick();
        Navigator.pop(context, date);
      },
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: h,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 26,
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? C.teal : (isToday ? C.limeBright.withOpacity(0.55) : Colors.transparent),
                borderRadius: BorderRadius.circular(14),
                border: isToday ? Border.all(color: C.popupInk, width: 1.4) : null,
              ),
              child: Text(n.toString().padLeft(2, '0'), style: inter(13, w: (sel || isToday) ? FontWeight.w700 : FontWeight.w300, color: C.popupInk)),
            ),
            if (widget.withDots)
              SizedBox(
                height: 8,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (hasP) Container(width: 6, height: 6, decoration: BoxDecoration(color: C.teal, shape: BoxShape.circle)),
                  if (hasP && hasI) const SizedBox(width: 3),
                  if (hasI) Container(width: 6, height: 6, decoration: BoxDecoration(color: C.lime, shape: BoxShape.circle)),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Task popup ─────────────────────────
Future<void> showTaskPopup(BuildContext context, String pid, String tid, {bool canOpenProject = true}) =>
    showPopup<void>(context, (ctx) => _TaskPanel(pid: pid, tid: tid, canOpenProject: canOpenProject));

class _TaskPanel extends StatefulWidget {
  final String pid;
  final String tid;
  final bool canOpenProject;
  const _TaskPanel({required this.pid, required this.tid, required this.canOpenProject});
  @override
  State<_TaskPanel> createState() => _TaskPanelState();
}

class _TaskPanelState extends State<_TaskPanel> {
  TextEditingController? desc;

  @override
  void dispose() {
    desc?.dispose();
    super.dispose();
  }

  Widget _col(String label, Widget pill) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [_label(label), const SizedBox(height: 5), Align(alignment: AlignmentDirectional.centerStart, child: pill)],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.project(widget.pid);
    final t = p?.task(widget.tid);
    if (p == null || t == null) return const SizedBox(height: 40);
    desc ??= TextEditingController(text: t.desc);

    String st;
    if (t.done) {
      st = 'DONE';
    } else if (dayOf(t.due) == s.today) {
      st = 'DUE TODAY';
    } else if (dayOf(t.due).isBefore(s.today)) {
      st = 'OVERDUE';
    } else {
      st = 'UPCOMING';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () async {
            final r = await promptText(context, title: 'TASK NAME', initial: t.name);
            if (r != null && r.trim().isNotEmpty) {
              t.name = r.trim();
              s.touch();
            }
          },
          child: Text(t.name.toUpperCase(), style: inter(24, w: FontWeight.w300, h: 1.1)),
        ),
        const SizedBox(height: 2),
        Text(p.name.toUpperCase(), style: inter(13, w: FontWeight.w800)),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _col('Status', Pill(st, bg: t.done ? C.teal : C.dark, fg: t.done ? C.navy : Colors.white, size: 10)),
          _col(
            'Due',
            GestureDetector(
              onTap: () async {
                final d = await pickDate(context, t.due);
                if (d != null) {
                  t.due = d;
                  s.touch();
                }
              },
              child: Pill(dPill(t.due), bg: C.lime, fg: C.navy, size: 10),
            ),
          ),
          _col(
            'Priority',
            GestureDetector(
              onTap: () {
                t.prio = Prio.values[(t.prio.index + 1) % 3];
                s.touch();
              },
              child: Pill(prioLabel(t.prio), bg: prioBg(t.prio), fg: prioFg(t.prio), size: 10),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _col(
            'Reminder',
            GestureDetector(
              onTap: () async {
                final r = await pickTime(context, t.timeMin ?? 9 * 60, allowClear: t.timeMin != null);
                if (r == null) return;
                t.timeMin = r < 0 ? null : r;
                if (r >= 0) s.setNotif(tasks: true);
                s.touch();
              },
              child: Pill(t.timeMin == null ? 'NO REMINDER' : fmtTime(t.timeMin!), bg: t.timeMin == null ? C.popupCell : C.limeBright, fg: C.navy, size: 10),
            ),
          ),
          _col(
            'Repeat',
            GestureDetector(
              onTap: () {
                const order = ['', 'daily', 'weekly', 'monthly'];
                t.repeat = order[(order.indexOf(t.repeat) + 1) % order.length];
                t.spawned = false;
                s.touch();
              },
              child: Pill(
                t.repeat == 'daily' ? 'DAILY' : (t.repeat == 'weekly' ? 'WEEKLY' : (t.repeat == 'monthly' ? 'MONTHLY' : 'NO REPEAT')),
                bg: t.repeat.isEmpty ? C.popupCell : C.limeBright,
                fg: C.navy,
                size: 10,
              ),
            ),
          ),
        ]),
        if (p.hrOn) ...[
          const SizedBox(height: 16),
          TaskTimerBox(project: p, task: t),
        ],
        const SizedBox(height: 16),
        _label('Description'),
        const SizedBox(height: 6),
        TField(controller: desc!, hint: 'Write a description ...', maxLines: 4, onChanged: (v) {
          t.desc = v;
          s.touch();
        }),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _col('Status', Pill(t.invoiced ? 'INVOICED' : 'NOT INVOICED', bg: C.tealDeep, fg: C.navy, size: 10)),
          if (p.retOn && !t.extra)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _label('Price'),
                const SizedBox(height: 5),
                Pill('IN RETAINER', bg: C.limeBright, fg: C.navy, size: 10),
              ],
            )
          else
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _label('Price'),
              const SizedBox(height: 5),
              Row(mainAxisSize: MainAxisSize.min, children: [
                GestureDetector(
                  onTap: () async {
                    final r = await showPopup<String>(
                      context,
                      (ctx) => Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('CURRENCY', style: inter(24, w: FontWeight.w300)),
                          const SizedBox(height: 14),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final c in kCurrencies)
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx, c),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                  decoration: BoxDecoration(color: c == t.cur ? C.teal : C.popupCell, borderRadius: BorderRadius.circular(14)),
                                  child: Text(c, style: inter(12, w: FontWeight.w700, color: C.popupInk)),
                                ),
                              ),
                          ]),
                        ],
                      ),
                    );
                    if (r != null) {
                      t.currency = r == kCurrency ? '' : r;
                      s.touch();
                    }
                  },
                  child: Pill(t.cur, bg: C.tealDeep, fg: C.navy, size: 10),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () async {
                    final r = await promptText(context,
                        title: 'PRICE', initial: t.price == 0 ? '' : t.price.toStringAsFixed(0), keyboard: TextInputType.number);
                    if (r != null) {
                      t.price = double.tryParse(r.replaceAll(',', '')) ?? t.price;
                      s.touch();
                    }
                  },
                  child: Pill(money(t.price), bg: C.limeBright, fg: C.navy, size: 10),
                ),
              ]),
            ],
          ),
        ]),
        const SizedBox(height: 18),
        ActionGrid([
          ActionTile(
            label: 'VIEW\nPROJECT',
            icon: Icons.fact_check_rounded,
            bg: C.popupCell,
            onTap: () {
              Navigator.pop(context);
              if (widget.canOpenProject) {
                Navigator.of(context).push(CupertinoPageRoute(builder: (_) => ProjectScreen(id: p.id)));
              }
            },
          ),
          ActionTile(
            label: 'RESCHEDULE\nTASK',
            icon: Icons.event_repeat_rounded,
            bg: C.popupCell,
            onTap: () async {
              final d = await pickDate(context, t.due);
              if (d != null) {
                t.due = d;
                s.touch();
              }
            },
          ),
          ActionTile(
            label: t.done ? 'MARK AS\nPENDING' : 'MARK AS\nDONE',
            icon: Icons.check_rounded,
            bg: C.popupCell,
            onTap: () {
              s.toggleTask(p, t);
              Navigator.pop(context);
            },
          ),
          ActionTile(
            label: 'DELETE\nTASK',
            icon: Icons.delete_outline_rounded,
            bg: C.dangerFill,
            fg: C.red,
            iconColor: C.red,
            onTap: () async {
              final ok = await confirmPopup(
                context,
                'Delete this task?',
                'DELETE',
                warn: 'This will permanently remove "${t.name}" from the project.',
              );
              if (ok && context.mounted) {
                s.deleteTask(p, t);
                Navigator.pop(context);
              }
            },
          ),
        ]),
      ],
    );
  }
}

// ───────────────────────── Invoice popup ─────────────────────────
/// Lets the user add a task that is not on an invoice yet. Finished tasks come first.
Future<Task?> _pickInvoiceTask(BuildContext context, AppState s, Invoice inv) {
  final list = s.invoiceable(inv);
  return showPopup<Task>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ADD TASK', style: inter(24, w: FontWeight.w300)),
        const SizedBox(height: 14),
        if (list.isEmpty) Text('No other tasks to add', style: inter(12, color: C.muted)),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 330),
          child: SingleChildScrollView(
            child: Column(children: [
              for (final t in list)
                Builder(builder: (_) {
                  // a task in another currency is converted to the invoice currency when added
                  final diff = inv.lines.isNotEmpty && t.cur != inv.cur;
                  const ok = true;
                  return GestureDetector(
                    onTap: ok ? () => Navigator.pop(ctx, t) : null,
                    child: Opacity(
                      opacity: ok ? 1 : 0.4,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
                        decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(16)),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(12.5, w: FontWeight.w500, color: C.popupInk)),
                              if (!t.done) Text('NOT DONE', style: inter(8.5, w: FontWeight.w700, color: C.red)),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          Pill(diff ? '≈ ${money(s.priceIn(t, inv))} ${inv.cur}' : '${money(t.price)} ${t.cur}', bg: C.limeBright, fg: C.navy, size: 9),
                        ]),
                      ),
                    ),
                  );
                }),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        PBtn('CANCEL', () => Navigator.pop(ctx)),
      ],
    ),
  );
}
Future<void> showInvoicePopup(BuildContext context, String invId, {bool edit = false}) =>
    showPopup<void>(context, (ctx) => _InvoicePanel(invId: invId, startEditing: edit));

class _LineCtl {
  final Line line;
  final TextEditingController name;
  final TextEditingController qty;
  final TextEditingController rate;
  _LineCtl(this.line)
      : name = TextEditingController(text: line.name),
        qty = TextEditingController(text: _num(line.qty)),
        rate = TextEditingController(text: _num(line.rate));
  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}

class _InvoicePanel extends StatefulWidget {
  final String invId;
  final bool startEditing;
  const _InvoicePanel({required this.invId, required this.startEditing});
  @override
  State<_InvoicePanel> createState() => _InvoicePanelState();
}

class _InvoicePanelState extends State<_InvoicePanel> {
  late bool editing = widget.startEditing;
  List<_LineCtl> ctl = [];
  bool loaded = false;

  void _load(Invoice inv) {
    ctl = inv.lines.map((l) => _LineCtl(l)).toList();
    loaded = true;
  }

  static String _numStr(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  Widget _sumRow(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(label, style: inter(11, w: bold ? FontWeight.w700 : FontWeight.w300, color: C.popupInk))),
          Text(value, style: inter(11, w: bold ? FontWeight.w700 : FontWeight.w500, color: C.popupInk)),
        ]),
      );

  Widget _cellText(String t, {bool left = false, bool light = true}) => Align(
        alignment: left ? AlignmentDirectional.centerStart : Alignment.center,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: left ? 12 : 2),
          child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(11.5, w: light ? FontWeight.w300 : FontWeight.w500, color: C.popupInk)),
        ),
      );

  Widget _cellField(TextEditingController c, ValueChanged<String> on, {bool left = false, bool num = false}) => Padding(
        padding: EdgeInsets.symmetric(horizontal: left ? 10 : 2),
        child: TextField(
          controller: c,
          onChanged: on,
          keyboardType: num ? TextInputType.number : TextInputType.text,
          textAlign: left ? TextAlign.start : TextAlign.center,
          style: inter(11.5, w: FontWeight.w500, color: C.popupInk),
          cursorColor: C.navy,
          decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
        ),
      );

  Widget _colBox(double? w, List<Widget> cells) {
    final box = Container(
      width: w,
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(14)),
      child: Column(children: [for (final c in cells) SizedBox(height: 26, child: c)]),
    );
    return w == null ? Expanded(child: box) : box;
  }

  Widget _head(String t, double? w) {
    final h = Center(child: Text(t, textAlign: TextAlign.center, style: inter(9.5, w: FontWeight.w400, color: C.popupInk, h: 1.15)));
    return w == null ? Expanded(child: h) : SizedBox(width: w, child: h);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final inv = s.invoice(widget.invId);
    final p = inv == null ? null : s.project(inv.projectId);
    if (inv == null || p == null) return const SizedBox(height: 40);
    if (!loaded) _load(inv);
    const g = SizedBox(width: 5);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(p.name.toUpperCase(), style: inter(24, w: FontWeight.w800, h: 1.1))),
          const SizedBox(width: 10),
          SizedBox(
            width: 104,
            child: Row(children: [
              ActionTile(
                label: editing ? 'SAVE\nINVOICE' : 'EDIT\nINVOICE',
                icon: editing ? Icons.check_rounded : Icons.edit_note_rounded,
                bg: C.popupCell,
                onTap: () {
                  setState(() => editing = !editing);
                  s.touch();
                },
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(p.client.isEmpty ? 'CLIENT NAME' : p.client.toUpperCase(), style: inter(11.5, color: C.popupInk)),
        Text(p.city.isEmpty ? 'City, Country' : p.city, style: inter(11.5, w: FontWeight.w300, color: C.popupInk)),
        Text('TEL: ${ltr(p.phone.isEmpty ? '+XXX XX XXX XXXX' : p.phone)}', style: inter(11.5, w: FontWeight.w300, color: C.popupInk)),
        if (p.email.isNotEmpty) Text(p.email, style: inter(11.5, w: FontWeight.w300, color: C.popupInk)),
        const SizedBox(height: 14),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(s.profile.name.toUpperCase(), style: inter(11.5, color: C.popupInk)),
            Text(s.profile.city, style: inter(11.5, w: FontWeight.w300, color: C.popupInk)),
            Text('TEL: ${ltr(s.profile.phone)}', style: inter(11.5, w: FontWeight.w300, color: C.popupInk)),
            if (s.profile.email.isNotEmpty) Text(s.profile.email, style: inter(11.5, w: FontWeight.w300, color: C.popupInk)),
            const SizedBox(height: 8),
            Container(width: 30, height: 1, color: C.popupInk),
          ]),
        ),
        const SizedBox(height: 18),
        Row(children: [
          _head('No.', 26),
          g,
          _head('TASKS', null),
          g,
          _head('COUNT', 38),
          g,
          _head('UNIT\nPRICE', 50),
          g,
          _head('TOTAL\nPRICE', 56),
        ]),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _colBox(26, [
            for (int i = 0; i < ctl.length; i++)
              editing
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        final c = ctl[i];
                        setState(() => ctl.removeAt(i));
                        s.removeInvoiceLine(inv, c.line);
                      },
                      child: Center(child: Icon(Icons.close_rounded, size: 15, color: C.red)),
                    )
                  : _cellText('${i + 1}'),
          ]),
          g,
          _colBox(null, [
            for (final c in ctl)
              editing
                  ? _cellField(c.name, (v) {
                      c.line.name = v;
                      s.touch();
                    }, left: true)
                  : _cellText(c.line.name, left: true),
          ]),
          g,
          _colBox(38, [
            for (final c in ctl)
              editing
                  ? _cellField(c.qty, (v) {
                      c.line.qty = double.tryParse(v) ?? 0;
                      s.touch();
                    }, num: true)
                  : _cellText(c.qty.text),
          ]),
          g,
          _colBox(50, [
            for (final c in ctl)
              editing
                  ? _cellField(c.rate, (v) {
                      c.line.rate = double.tryParse(v) ?? 0;
                      s.touch();
                    }, num: true)
                  : _cellText(c.rate.text),
          ]),
          g,
          _colBox(56, [for (final c in ctl) _cellText(money(c.line.total))]),
        ]),
        if (editing) ...[
          const SizedBox(height: 10),
          Row(children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                final t = await _pickInvoiceTask(context, s, inv);
                if (t != null) {
                  s.addTaskToInvoice(inv, t);
                  setState(() => ctl.add(_LineCtl(inv.lines.last)));
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('+ ADD TASK', style: inter(11.5, w: FontWeight.w700, color: C.popupInk)),
              ),
            ),
            const SizedBox(width: 22),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                s.addCustomLine(inv);
                setState(() => ctl.add(_LineCtl(inv.lines.last)));
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('+ ADD LINE', style: inter(11.5, w: FontWeight.w700, color: C.popupInk)),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            GestureDetector(
              onTap: () async {
                final r = await promptText(context,
                    title: 'DISCOUNT', initial: inv.discount == 0 ? '' : _numStr(inv.discount), hint: 'Amount in ${inv.cur}', keyboard: TextInputType.number);
                if (r != null) {
                  inv.discount = double.tryParse(r.replaceAll(',', '')) ?? 0;
                  s.touch();
                }
              },
              child: Pill('DISCOUNT: ${inv.discount == 0 ? '—' : money(inv.discount)}', bg: C.popupCell, fg: C.popupInk, size: 10, hPad: 14),
            ),
            GestureDetector(
              onTap: () async {
                final r = await promptText(context,
                    title: 'TAX / VAT %', initial: inv.taxPct == 0 ? '' : _numStr(inv.taxPct), hint: 'e.g. 14', keyboard: TextInputType.number);
                if (r != null) {
                  inv.taxPct = double.tryParse(r.replaceAll(',', '')) ?? 0;
                  s.touch();
                }
              },
              child: Pill('TAX: ${inv.taxPct == 0 ? '—' : '${_numStr(inv.taxPct)}%'}', bg: C.popupCell, fg: C.popupInk, size: 10, hPad: 14),
            ),
            GestureDetector(
              onTap: () async {
                final r = await promptText(context, title: 'NOTES', initial: inv.notes, hint: 'Notes or terms shown on the invoice', maxLines: 5);
                if (r != null) {
                  inv.notes = r.trim();
                  s.touch();
                }
              },
              child: Pill(inv.notes.isEmpty ? 'NOTES: —' : 'NOTES ✓', bg: C.popupCell, fg: C.popupInk, size: 10, hPad: 14),
            ),
          ]),
        ],
        if (inv.discount > 0 || inv.taxPct > 0) ...[
          const SizedBox(height: 12),
          _sumRow('SUBTOTAL', '${money(inv.subtotal)} ${inv.cur}'),
          if (inv.discountAmt > 0) _sumRow('DISCOUNT', '- ${money(inv.discountAmt)} ${inv.cur}'),
          if (inv.taxPct > 0) _sumRow('TAX ${_numStr(inv.taxPct)}%', '${money(inv.taxAmt)} ${inv.cur}'),
          _sumRow('TOTAL', '${money(inv.total)} ${inv.cur}', bold: true),
        ],
        if (!editing && inv.notes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(inv.notes, style: inter(10.5, w: FontWeight.w300, color: C.popupInk)),
        ],
        const SizedBox(height: 22),
        Text(inv.quote ? 'QUOTE' : 'INVOICE', style: inter(16, w: FontWeight.w300, color: C.popupInk)),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
          decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(style: inter(11, color: C.popupInk), children: [
              TextSpan(text: inv.quote ? 'QUOTE NUMBER: ' : 'INVOICE NUMBER: ', style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: inv.code),
            ])),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Pill(invStatus(inv, s.today).label, bg: invStatus(inv, s.today).bg, fg: invStatus(inv, s.today).fg, size: 10, hPad: 16),
              GestureDetector(
                onTap: () async {
                  final d = await pickDate(context, inv.due);
                  if (d != null) {
                    inv.due = d;
                    s.touch();
                  }
                },
                child: Pill(dPill(inv.due), bg: C.lime, fg: C.navy, size: 10, hPad: 16),
              ),
              Pill('TOTAL: ${money(inv.total)} ${inv.cur}', bg: C.navy, fg: Colors.white, size: 10, hPad: 16),
              if (inv.paidAmount > 0 && !inv.quote) Pill('PAID: ${money(inv.paidAmount)} ${inv.cur}', bg: C.limeBright, fg: C.navy, size: 10, hPad: 16),
              if (inv.partial) Pill('BALANCE: ${money(inv.balance)} ${inv.cur}', bg: C.red, fg: Colors.white, size: 10, hPad: 16),
            ]),
            if (!inv.quote && inv.payments.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('PAYMENTS', style: inter(10, w: FontWeight.w700, color: C.popupInk)),
              const SizedBox(height: 4),
              for (final pay in inv.payments)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(dPill(pay.at), style: inter(11, w: FontWeight.w300, color: C.popupInk))),
                    Text('${money(pay.amount)} ${inv.cur}', style: inter(11, w: FontWeight.w600, color: C.popupInk)),
                    const SizedBox(width: 10),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () async {
                        final ok = await confirmPopup(context, 'Remove this payment?', 'REMOVE',
                            warn: 'The payment of ${money(pay.amount)} ${inv.cur} will be removed from the invoice.');
                        if (ok) s.removePayment(inv, pay);
                      },
                      child: Icon(Icons.close_rounded, size: 16, color: C.red),
                    ),
                  ]),
                ),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        if (inv.quote) ...[
          Row(children: [
            Expanded(
              child: _AttachChip(
                label: 'ATTACH CV',
                on: inv.attCv,
                available: DocsService.exists(s.profile.cvPath),
                onTap: () {
                  if (!DocsService.exists(s.profile.cvPath)) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Upload your CV in Profile first')));
                    return;
                  }
                  inv.attCv = !inv.attCv;
                  s.touch();
                  setState(() {});
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _AttachChip(
                label: 'ATTACH PORTFOLIO',
                on: inv.attPf,
                available: DocsService.exists(s.profile.pfPath),
                onTap: () {
                  if (!DocsService.exists(s.profile.pfPath)) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Upload your portfolio in Profile first')));
                    return;
                  }
                  inv.attPf = !inv.attPf;
                  s.touch();
                  setState(() {});
                },
              ),
            ),
          ]),
          const SizedBox(height: 8),
        ],
        ActionGrid([
          ActionTile(
            label: inv.quote ? 'SEND\nQUOTE' : 'SEND\nINVOICE',
            icon: Icons.send_rounded,
            bg: C.popupCell,
            onTap: () => _sendByEmail(context, s, inv, p),
          ),
          ActionTile(
            label: 'DOWNLOAD\nAS PDF',
            icon: Icons.download_rounded,
            bg: C.popupCell,
            onTap: () => PdfService.share(inv, p, s.profile),
          ),
          if (inv.quote)
            ActionTile(
              label: 'MAKE AN\nINVOICE',
              icon: Icons.receipt_long_rounded,
              bg: C.limeBright,
              iconColor: C.navy,
              fg: kNeo ? const Color(0xFF15161A) : null,
              onTap: () async {
                final ok = await confirmPopup(context, 'Turn this quote into an invoice?', 'CREATE INVOICE',
                    warn: 'It gets the next invoice number and a new due date. Its tasks are marked as invoiced.');
                if (ok && context.mounted) {
                  s.convertQuote(inv);
                  setState(() {});
                }
              },
            )
          else
            ActionTile(
              label: 'RECORD\nPAYMENT',
              icon: Icons.add_card_rounded,
              bg: C.popupCell,
              onTap: () => _recordPayment(context, s, inv),
            ),
          if (!inv.quote && !inv.paid)
            ActionTile(
              label: 'REMIND\nCLIENT',
              icon: Icons.notifications_active_rounded,
              bg: C.popupCell,
              onTap: () => showRemindDialog(context, inv),
            ),
          if (!inv.quote)
            ActionTile(
              label: inv.paid ? 'MARK AS\nUNPAID' : 'MARK AS\nPAID',
              icon: Icons.account_balance_wallet_rounded,
              bg: C.popupCell,
              onTap: () => s.setPaid(inv, !inv.paid),
            ),
          ActionTile(
            label: inv.quote ? 'DELETE\nQUOTE' : 'DELETE\nINVOICE',
            icon: Icons.delete_outline_rounded,
            bg: C.dangerFill,
            fg: C.red,
            iconColor: C.red,
            onTap: () async {
              final ok = await confirmPopup(
                context,
                inv.quote ? 'Delete this quote?' : 'Delete this invoice?',
                'DELETE',
                warn: 'Invoice ${inv.code} will be permanently deleted. Its tasks go back to "not invoiced".',
              );
              if (ok && context.mounted) {
                s.deleteInvoice(inv);
                Navigator.pop(context);
              }
            },
          ),
        ]),
      ],
    );
  }
}

/// Opens the email app with the client's address, subject and message filled in.
Future<void> _sendByEmail(BuildContext context, AppState s, Invoice inv, Project p) async {
  var email = p.email;
  if (email.isEmpty) {
    final r = await promptText(context, title: 'CLIENT EMAIL', hint: 'name@company.com', keyboard: TextInputType.emailAddress);
    if (r == null || r.trim().isEmpty) return;
    email = r.trim();
    final c = p.clientObj;
    if (c != null) {
      c.email = email;
      s.touch();
    }
  }
  final ar = kLang == 'ar';
  final what = inv.quote ? (ar ? 'عرض سعر' : 'Quote') : (ar ? 'فاتورة' : 'Invoice');
  final amount = inv.quote || !inv.partial ? inv.total : inv.balance;
  final subject = '$what ${inv.code} - ${p.name}';
  final body = ar
      ? 'مرحباً ${p.client}،\n\nمرفق $what ${inv.code} بمبلغ ${money(amount)} ${inv.cur}.\n${inv.quote ? 'صالح حتى' : 'تاريخ الاستحقاق'}: ${dPill(inv.due)}.\n\nشكراً لك،\n${s.profile.name}'
      : 'Hello ${p.client},\n\nPlease find ${what.toLowerCase()} ${inv.code} for ${money(amount)} ${inv.cur}.\n${inv.quote ? 'Valid until' : 'Due date'}: ${dPill(inv.due)}.\n\nThank you,\n${s.profile.name}';
  final extra = <String>[
    if (inv.quote && inv.attCv && DocsService.exists(s.profile.cvPath)) s.profile.cvPath,
    if (inv.quote && inv.attPf && DocsService.exists(s.profile.pfPath)) s.profile.pfPath,
  ];
  if (extra.isNotEmpty) {
    // an email with attachments goes through the share sheet (pick your email app there)
    try {
      final bytes = await PdfService.build(inv, p, s.profile);
      final dir = await getTemporaryDirectory();
      final pdf = File('${dir.path}/${PdfService.fileName(inv)}');
      await pdf.writeAsBytes(bytes);
      await DocsService.share([pdf.path, ...extra], subject: subject, text: body);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not prepare the email ($e)')));
    }
    return;
  }
  final uri = Uri.parse('mailto:$email?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}');
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No email app found on this phone')));
  }
}


/// Asks for the amount (what is left by default) and the date of a payment.
Future<void> _recordPayment(BuildContext context, AppState s, Invoice inv) async {
  final amount = TextEditingController(text: _fmtAmt(inv.balance > 0 ? inv.balance : inv.total));
  var date = DateTime.now();
  final ok = await showPopup<bool>(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RECORD PAYMENT', style: inter(22, w: FontWeight.w300)),
          const SizedBox(height: 6),
          Text('${inv.code}  ·  balance ${money(inv.balance)} ${inv.cur}', style: inter(10.5, color: C.muted)),
          const SizedBox(height: 14),
          TField(controller: amount, hint: 'Amount in ${inv.cur}', keyboard: TextInputType.number),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () async {
              final d = await pickDate(ctx, date);
              if (d != null) set(() => date = d);
            },
            child: Pill(dPill(date), bg: C.lime, fg: C.navy, size: 11, hPad: 20),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx, false))),
            const SizedBox(width: 8),
            Expanded(child: PBtn('SAVE', () => Navigator.pop(ctx, true), primary: true)),
          ]),
        ],
      ),
    ),
  );
  if (ok != true) return;
  final v = double.tryParse(amount.text.replaceAll(',', '').trim()) ?? 0;
  if (v > 0) s.addPayment(inv, v, date);
}

String _fmtAmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

// ───────────────────────── Monthly retainer ─────────────────────────
Future<void> showRetainerPopup(BuildContext context, String projectId) =>
    showPopup<void>(context, (ctx) => _RetainerPanel(projectId: projectId));

class _RetainerPanel extends StatelessWidget {
  final String projectId;
  const _RetainerPanel({required this.projectId});

  Widget _chip(String t, bool on, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: on ? C.teal : C.popupCell, borderRadius: BorderRadius.circular(14)),
          child: Text(t, style: inter(12, w: FontWeight.w700, color: C.popupInk)),
        ),
      );

  Future<String?> _pickCur(BuildContext context, String current) => showPopup<String>(
        context,
        (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('CURRENCY', style: inter(24, w: FontWeight.w300)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in kCurrencies) _chip(c, c == current, () => Navigator.pop(ctx, c)),
            ]),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.project(projectId);
    if (p == null) return const SizedBox(height: 40);
    void changed() => s.touch();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('MONTHLY RETAINER', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 6),
        Text('The whole project is billed at the monthly price. Tasks have no price; add a paid task for extra work.', style: inter(10.5, color: C.muted)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _label('Retainer')),
          GestureDetector(
            onTap: () => s.setRetainerOn(p, !p.retOn),
            child: Pill(p.retOn ? 'ON' : 'OFF', bg: p.retOn ? C.lime : C.popupCell, fg: C.navy, size: 10, hPad: 18),
          ),
        ]),
        const SizedBox(height: 14),
        _label('Amount per month'),
        const SizedBox(height: 6),
        Row(children: [
          GestureDetector(
            onTap: () async {
              final r = await _pickCur(context, p.retCurrency);
              if (r != null) {
                p.retCur = r == kCurrency ? '' : r;
                changed();
              }
            },
            child: Pill(p.retCurrency, bg: C.tealDeep, fg: C.navy, size: 10),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () async {
              final r = await promptText(context,
                  title: 'AMOUNT PER MONTH', initial: p.retAmount == 0 ? '' : p.retAmount.toStringAsFixed(0), keyboard: TextInputType.number);
              if (r != null) {
                p.retAmount = double.tryParse(r.replaceAll(',', '')) ?? p.retAmount;
                changed();
              }
            },
            child: Pill(money(p.retAmount), bg: C.limeBright, fg: C.navy, size: 10),
          ),
        ]),
        const SizedBox(height: 14),
        const SizedBox(height: 18),
        PBtn('CLOSE', () => Navigator.pop(context), primary: true),
      ],
    );
  }
}


// ───────────────────────── Time picker ─────────────────────────
/// Returns minutes after midnight, -1 when the time was cleared, null when closed.
Future<int?> pickTime(BuildContext context, int initial, {bool allowClear = false, String title = 'REMINDER TIME'}) {
  int value = initial;
  return showPopup<int>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 10),
        SizedBox(
          height: 170,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: CupertinoTheme(
              data: CupertinoThemeData(textTheme: CupertinoTextThemeData(dateTimePickerTextStyle: inter(21, color: C.popupInk))),
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                use24hFormat: false,
                initialDateTime: DateTime(2000, 1, 1, initial ~/ 60, initial % 60),
                onDateTimeChanged: (d) => value = d.hour * 60 + d.minute,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          if (allowClear) ...[
            Expanded(child: PBtn('CLEAR', () => Navigator.pop(ctx, -1))),
            const SizedBox(width: 10),
          ],
          Expanded(child: PBtn('SET', () => Navigator.pop(ctx, value), primary: true)),
        ]),
      ],
    ),
  );
}


// ───────────────────────── Hourly rate ─────────────────────────
Future<void> showHourlyPopup(BuildContext context, String projectId) =>
    showPopup<void>(context, (ctx) => _HourlyPanel(projectId: projectId));

class _HourlyPanel extends StatelessWidget {
  final String projectId;
  const _HourlyPanel({required this.projectId});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.project(projectId);
    if (p == null) return const SizedBox(height: 40);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('HOURLY RATE', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 6),
        Text('Start and finish a timer on each task. Its price becomes the hours worked times your hourly rate.', style: inter(10.5, color: C.muted)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _label('Hourly billing')),
          GestureDetector(
            onTap: () => s.setHourlyOn(p, !p.hrOn),
            child: Pill(p.hrOn ? 'ON' : 'OFF', bg: p.hrOn ? C.lime : C.popupCell, fg: C.navy, size: 10, hPad: 18),
          ),
        ]),
        const SizedBox(height: 14),
        _label('Rate per hour'),
        const SizedBox(height: 6),
        Row(children: [
          GestureDetector(
            onTap: () async {
              final r = await showPopup<String>(
                context,
                (ctx) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CURRENCY', style: inter(24, w: FontWeight.w300)),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final c in kCurrencies)
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx, c),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(color: c == p.hrCurrency ? C.teal : C.popupCell, borderRadius: BorderRadius.circular(14)),
                            child: Text(c, style: inter(12, w: FontWeight.w700, color: C.popupInk)),
                          ),
                        ),
                    ]),
                  ],
                ),
              );
              if (r != null) {
                p.hrCur = r == kCurrency ? '' : r;
                s.touch();
              }
            },
            child: Pill(p.hrCurrency, bg: C.tealDeep, fg: C.navy, size: 10),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () async {
              final r = await promptText(context, title: 'RATE PER HOUR', initial: p.hrRate == 0 ? '' : p.hrRate.toStringAsFixed(0), keyboard: TextInputType.number);
              if (r != null) {
                p.hrRate = double.tryParse(r.replaceAll(',', '')) ?? p.hrRate;
                for (final t in p.tasks) {
                  if (!t.invoiced) s.applyHourly(p, t);
                }
                s.touch();
              }
            },
            child: Pill('${money(p.hrRate)} / H', bg: C.limeBright, fg: C.navy, size: 10),
          ),
        ]),
        const SizedBox(height: 18),
        PBtn('CLOSE', () => Navigator.pop(context), primary: true),
      ],
    );
  }
}

String fmtClock(int ms) {
  final s = ms ~/ 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two((s % 3600) ~/ 60)}:${two(s % 60)}';
}

/// Start / finish a timer on a task; shows the running clock and the price so far.
class TaskTimerBox extends StatefulWidget {
  final Project project;
  final Task task;
  const TaskTimerBox({super.key, required this.project, required this.task});
  @override
  State<TaskTimerBox> createState() => _TaskTimerBoxState();
}

class _TaskTimerBoxState extends State<TaskTimerBox> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.task.running) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final p = widget.project;
    final t = widget.task;
    final ms = t.elapsedMs;
    final price = p.hrRate * ms / 3600000;
    final tc = t.running ? (kNeo ? const Color(0xFF15161A) : C.navy) : C.popupInk;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
      decoration: BoxDecoration(color: t.running ? C.limeBright : C.popupCell, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.running ? 'COUNTING TIME' : 'TIME SPENT', style: inter(9, w: FontWeight.w700, color: tc)),
            const SizedBox(height: 2),
            Directionality(textDirection: TextDirection.ltr, child: Text(fmtClock(ms), style: inter(26, w: FontWeight.w300, color: tc))),
            if (p.hrRate > 0) Text('≈ ${money(price)} ${p.hrCurrency}', style: inter(10.5, w: FontWeight.w600, color: tc)),
          ]),
        ),
        GestureDetector(
          onTap: () {
            if (t.running) {
              s.finishTimer(p, t);
            } else {
              s.startTimer(p, t);
            }
            setState(() {});
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            decoration: BoxDecoration(color: t.running ? C.navy : C.teal, borderRadius: BorderRadius.circular(16)),
            child: Text(t.running ? 'FINISH' : (ms > 0 ? 'RESUME' : 'START'), style: inter(11, w: FontWeight.w800, color: (t.running || kNeo) ? Colors.white : C.navy)),
          ),
        ),
      ]),
    );
  }
}


class _AttachChip extends StatelessWidget {
  final String label;
  final bool on, available;
  final VoidCallback onTap;
  const _AttachChip({required this.label, required this.on, required this.available, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on ? C.limeBright : C.popupCell,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: on ? (kNeo ? Colors.transparent : C.navy) : Colors.transparent, width: 1.4),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(on ? Icons.check_circle_rounded : Icons.attach_file_rounded, size: 16, color: available ? (on && kNeo ? const Color(0xFF15161A) : C.popupInk) : C.muted),
            const SizedBox(width: 6),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(10, w: FontWeight.w800, color: available ? (on && kNeo ? const Color(0xFF15161A) : C.popupInk) : C.muted))),
          ]),
        ),
      );
}
