import 'package:flutter/material.dart' hide Text;
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../dialogs.dart';
import '../docs_service.dart';
import '../extras.dart';
import '../models.dart';
import '../portal.dart';
import '../rates.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'documents_page.dart';
import 'expenses_page.dart';

/// Income received on a project minus what was spent on it, in the space currency.
({double income, double spent, double profit}) projectProfit(AppState s, Project p) {
  double income = 0, spent = 0;
  for (final i in s.invoicesOf(p.id)) {
    if (i.quote) continue;
    for (final pay in i.payments) {
      income += Rates.convert(pay.amount, i.cur, kCurrency) ?? 0;
    }
  }
  for (final e in s.expensesOf(p.id)) {
    spent += Rates.convert(e.amount, e.currency.isEmpty ? kCurrency : e.currency, kCurrency) ?? 0;
  }
  return (income: income, spent: spent, profit: income - spent);
}

/// Two small cards under the retainer / hourly row: revision rounds and profit.
class ProjectStatCards extends StatelessWidget {
  final Project p;
  const ProjectStatCards({super.key, required this.p});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final pr = projectProfit(s, p);
    final over = p.revAllowed > 0 && p.revUsed > p.revAllowed;
    final atLimit = p.revAllowed > 0 && p.revUsed == p.revAllowed;
    Widget card(String label, String value, Color bg, Color fg, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 12, 11),
              decoration: cardDeco(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, maxLines: 1, style: inter(9.5, w: FontWeight.w700, color: C.ink)),
                const SizedBox(height: 7),
                FittedBox(fit: BoxFit.scaleDown, child: Pill(value, bg: bg, fg: fg, size: 9)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
      child: Row(children: [
        card(
          'REVISIONS',
          p.revAllowed > 0 ? '${p.revUsed} / ${p.revAllowed} USED' : (p.revUsed > 0 ? '${p.revUsed} ROUNDS' : 'OFF'),
          over ? C.red : (atLimit ? C.amber : (p.revAllowed > 0 || p.revUsed > 0 ? C.lime : C.tealSoft)),
          over ? Colors.white : C.ink,
          () => showRevisionsPopup(context, p.id),
        ),
        const SizedBox(width: 10),
        card(
          'EXPENSES & PROFIT',
          s.expensesOf(p.id).isEmpty ? 'ADD EXPENSE' : '${pr.profit < 0 ? '-' : ''}${money(pr.profit.abs())} $kCurrency',
          s.expensesOf(p.id).isEmpty ? C.tealSoft : (pr.profit < 0 ? C.red : C.lime),
          s.expensesOf(p.id).isNotEmpty && pr.profit < 0 ? Colors.white : C.ink,
          () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => ExpensesPage(projectId: p.id))),
        ),
      ]),
    );
  }
}

Future<void> showRevisionsPopup(BuildContext context, String projectId) =>
    showPopup<void>(context, (ctx) => _RevisionsPanel(projectId: projectId));

class _RevisionsPanel extends StatelessWidget {
  final String projectId;
  const _RevisionsPanel({required this.projectId});

  Widget _step(String label, int v, VoidCallback minus, VoidCallback plus) => Row(children: [
        Expanded(child: Text(label, style: inter(12.5, w: FontWeight.w600, color: C.popupInk))),
        GestureDetector(
          onTap: minus,
          child: Container(width: 34, height: 34, decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(12)), child: Icon(Icons.remove_rounded, size: 18, color: C.popupInk)),
        ),
        SizedBox(width: 46, child: Center(child: Text('$v', style: inter(18, w: FontWeight.w800, color: C.popupInk)))),
        GestureDetector(
          onTap: plus,
          child: Container(width: 34, height: 34, decoration: BoxDecoration(color: C.teal, borderRadius: BorderRadius.circular(12)), child: Icon(Icons.add_rounded, size: 18, color: C.popupInk)),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.project(projectId);
    if (p == null) return const SizedBox(height: 40);
    final over = p.revAllowed > 0 && p.revUsed > p.revAllowed;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('REVISIONS', style: inter(22, w: FontWeight.w300)),
      const SizedBox(height: 6),
      Text('Count the rounds of changes the client asks for. Set how many are included in the price (0 = not tracked).', style: inter(10.5, color: C.muted)),
      const SizedBox(height: 16),
      _step('Included in the price', p.revAllowed, () => s.setRevisionsAllowed(p, p.revAllowed - 1), () => s.setRevisionsAllowed(p, p.revAllowed + 1)),
      const SizedBox(height: 12),
      _step('Rounds used so far', p.revUsed, () => s.addRevision(p, -1), () => s.addRevision(p, 1)),
      if (over) ...[
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
          child: Text('The included revisions are used up. Extra rounds can be billed as a paid task.', style: inter(11, color: const Color(0xFF9B2C26), h: 1.35)),
        ),
        const SizedBox(height: 10),
        PBtn('ADD A PAID REVISION TASK', () {
          final t = s.addTask(p);
          t.name = kLang == 'ar' ? 'جولة تعديلات إضافية ${p.revUsed - p.revAllowed}' : 'Extra revision round ${p.revUsed - p.revAllowed}';
          if (p.retOn) t.extra = true;
          s.touch();
          Navigator.pop(context);
        }),
      ],
      const SizedBox(height: 16),
      PBtn('DONE', () => Navigator.pop(context), primary: true),
    ]);
  }
}

/// Files and web links kept with the project (Drive, Figma, Behance, references ...).
class ProjectFiles extends StatelessWidget {
  final Project p;
  const ProjectFiles({super.key, required this.p});

  Future<void> _open(BuildContext context, ProjLink l) async {
    if (l.file) {
      if (DocsService.exists(l.url)) {
        await DocsService.share([l.url], subject: l.name);
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('This file is no longer on the phone')));
      }
      return;
    }
    var u = l.url.trim();
    if (!u.startsWith('http')) u = 'https://$u';
    try {
      await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _addLink(BuildContext context, AppState s) async {
    final name = TextEditingController();
    final url = TextEditingController();
    final ok = await showPopup<bool>(
      context,
      (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('NEW LINK', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        TField(controller: name, hint: 'Name (Figma, Drive ...)'),
        const SizedBox(height: 10),
        TField(controller: url, hint: 'https://', keyboard: TextInputType.url),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx, false))),
          const SizedBox(width: 8),
          Expanded(child: PBtn('SAVE', () => Navigator.pop(ctx, true), primary: true)),
        ]),
      ]),
    );
    if (ok != true || url.text.trim().isEmpty) return;
    s.addLink(p, ProjLink(name.text.trim().isEmpty ? url.text.trim() : name.text.trim(), url.text.trim()));
  }

  Future<void> _addFile(BuildContext context, AppState s) async {
    try {
      final r = await DocsService.pick('p${p.id.hashCode & 0xFFFF}', any: true);
      if (r != null) s.addLink(p, ProjLink(r.name, r.path, file: true));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not add the file ($e)')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final l in p.links)
        GestureDetector(
          onTap: () => _open(context, l),
          child: Container(
            margin: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 8),
            padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 10, 11),
            decoration: cardDeco(18),
            child: Row(children: [
              Icon(l.file ? Icons.insert_drive_file_rounded : Icons.link_rounded, size: 18, color: C.navy),
              const SizedBox(width: 10),
              Expanded(child: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(12.5, color: C.ink))),
              GestureDetector(
                onTap: () async {
                  final ok = await confirmPopup(context, 'Remove this item?', 'REMOVE', warn: '"${l.name}" will be removed from the project.');
                  if (ok) {
                    if (l.file) await DocsService.remove(l.url);
                    s.removeLink(p, l);
                  }
                },
                child: Icon(Icons.close_rounded, size: 16, color: C.muted),
              ),
            ]),
          ),
        ),
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(26, 4, 20, 16),
        child: Row(children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _addLink(context, s),
            child: Text('+ ADD LINK', style: inter(12.5, w: FontWeight.w700, color: C.ink)),
          ),
          const SizedBox(width: 22),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _addFile(context, s),
            child: Text('+ ADD FILE', style: inter(12.5, w: FontWeight.w700, color: C.ink)),
          ),
        ]),
      ),
    ]);
  }
}

/// Proposal, contract and client page buttons of a project.
class ProjectDocsRow extends StatelessWidget {
  final Project p;
  const ProjectDocsRow({super.key, required this.p});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nProp = s.docsOf(p.id, kind: 'proposal').length;
    final nCon = s.docsOf(p.id, kind: 'contract').length;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 10),
      child: Row(children: [
        ActionTile(
          label: nProp == 0 ? 'PROPOSAL' : 'PROPOSALS ($nProp)',
          icon: Icons.description_rounded,
          onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => DocsPage(projectId: p.id, kind: 'proposal'))),
        ),
        const SizedBox(width: 10),
        ActionTile(
          label: nCon == 0 ? 'CONTRACT' : 'CONTRACTS ($nCon)',
          icon: Icons.gavel_rounded,
          onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => DocsPage(projectId: p.id, kind: 'contract'))),
        ),
        const SizedBox(width: 10),
        ActionTile(
          label: 'CLIENT\nPAGE',
          icon: Icons.language_rounded,
          onTap: () => shareClientPortal(context, p),
        ),
      ]),
    );
  }
}
