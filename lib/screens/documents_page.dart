import 'package:flutter/material.dart' hide Text;
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../doc_engine.dart';
import '../doc_md.dart';
import '../extras.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'section_editor.dart';
import 'sub_page.dart';

/// Proposals and contracts. [projectId] '' = all of them; [kind] '' = both kinds.
class DocsPage extends StatelessWidget {
  final String projectId;
  final String kind;
  const DocsPage({super.key, this.projectId = '', this.kind = ''});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = s.allDocs.where((d) => (projectId.isEmpty || d.projectId == projectId) && (kind.isEmpty || d.kind == kind)).toList()..sort((a, b) => b.at.compareTo(a.at));
    final title = kind == 'contract' ? 'CONTRACTS' : (kind == 'proposal' ? 'PROPOSALS' : 'DOCUMENTS');
    return SubPage(
      title: title,
      sub: '${list.length}',
      actions: [
        SquareBtn(bg: C.cream, onTap: () => importDocFlow(context, projectId: projectId, kind: kind), child: Icon(Icons.content_paste_go_rounded, size: 20, color: kNeo ? const Color(0xFF15161A) : C.navy)),
        SquareBtn(bg: C.limeBright, onTap: () => createDocFlow(context, projectId: projectId, kind: kind), child: Icon(Icons.add_rounded, size: 22, color: kNeo ? const Color(0xFF15161A) : C.navy)),
      ],
      children: [
        if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 30), child: EmptyState()),
        for (int i = 0; i < list.length; i++)
          Reveal(
            index: i,
            child: SwipeDelete(
              itemKey: 'doc_${list[i].id}',
              title: 'Delete this document?',
              warn: 'This will permanently remove "${list[i].title}".',
              onDelete: () => s.deleteDoc(list[i]),
              child: Pressable(
                scale: 0.98,
                haptic: false,
                onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => DocEditorPage(docId: list[i].id))),
                child: Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 16, 14),
                  decoration: cardDeco(22),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(list[i].title, maxLines: 2, overflow: TextOverflow.ellipsis, style: inter(14, w: FontWeight.w700, color: C.ink)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, children: [
                          Pill(list[i].kind == 'contract' ? 'CONTRACT' : 'PROPOSAL', bg: list[i].kind == 'contract' ? C.tealSoft : C.lime, fg: C.ink, size: 8.5),
                          Pill(list[i].lang == 'ar' ? 'عربي' : 'EN', bg: C.cream, fg: C.navy, size: 8.5),
                          Pill(dPill(list[i].at), bg: C.cream, fg: C.navy, size: 8.5),
                        ]),
                      ]),
                    ),
                    Icon(Icons.chevron_right_rounded, color: C.muted),
                  ]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Asks what to make (kind, project, language, quote) and opens the editor on the result.
Future<void> createDocFlow(BuildContext context, {String projectId = '', String kind = ''}) async {
  final s = context.read<AppState>();
  var k = kind.isEmpty ? 'proposal' : kind;
  var pid = projectId.isNotEmpty ? projectId : (s.projects.isEmpty ? '' : s.projects.first.id);
  var lang = kLang;
  var qid = '';
  var wantPaste = false;
  if (s.projects.isEmpty) return;
  final ok = await showPopup<bool>(
    context,
    (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget chip(String t, bool on, VoidCallback f) => GestureDetector(
            onTap: f,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: on ? C.selFill : C.popupCell, borderRadius: BorderRadius.circular(13)),
              child: Text(t, style: inter(9.5, w: FontWeight.w700, color: on ? C.onSel : C.popupInk)),
            ),
          );
      final quotes = s.invoicesOf(pid).where((i) => i.quote).toList();
      if (!quotes.any((q) => q.id == qid)) qid = quotes.isEmpty ? '' : quotes.first.id;
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('NEW DOCUMENT', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        if (kind.isEmpty)
          Wrap(spacing: 6, children: [chip('PROPOSAL', k == 'proposal', () => set(() => k = 'proposal')), chip('CONTRACT', k == 'contract', () => set(() => k = 'contract'))]),
        if (projectId.isEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final p in s.projects) chip(p.name.toUpperCase(), p.id == pid, () => set(() => pid = p.id))]),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 6, children: [chip('ENGLISH', lang == 'en', () => set(() => lang = 'en')), chip('العربية', lang == 'ar', () => set(() => lang = 'ar'))]),
        if (k == 'proposal' && quotes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('PRICE FROM QUOTE', style: inter(9.5, w: FontWeight.w700, color: C.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final q in quotes) chip('${q.code}  ${money(q.total)} ${q.cur}', q.id == qid, () => set(() => qid = q.id))]),
        ],
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx, false))),
          const SizedBox(width: 8),
          Expanded(child: PBtn('CREATE', () => Navigator.pop(ctx, true), primary: true)),
        ]),
        const SizedBox(height: 14),
        Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              wantPaste = true;
              Navigator.pop(ctx, false);
            },
            child: Padding(padding: const EdgeInsets.all(6), child: Text('OR PASTE A FULL TEXT', style: inter(10.5, w: FontWeight.w700, color: C.muted))),
          ),
        ),
      ]);
    }),
  );
  if (wantPaste) {
    if (context.mounted) await importDocFlow(context, projectId: pid, kind: k);
    return;
  }
  if (ok != true) return;
  final p = s.project(pid);
  if (p == null) return;
  Invoice? q;
  for (final i in s.invoicesOf(pid)) {
    if (i.id == qid) q = i;
  }
  final d = k == 'contract' ? DocTemplates.contract(s, p, lang: lang) : DocTemplates.proposal(s, p, quote: q, lang: lang);
  s.addDoc(d);
  if (context.mounted) Navigator.of(context).push(CupertinoPageRoute(builder: (_) => DocEditorPage(docId: d.id)));
}

/// Paste a whole proposal or contract: it is split into titled sections, lists and numbering are kept,
/// and the result opens in the editor. [text] pre-fills the box (used when the assistant gets a long message).
Future<bool> importDocFlow(BuildContext context, {String projectId = '', String kind = '', String text = ''}) async {
  final s = context.read<AppState>();
  if (s.projects.isEmpty) return false;
  final box = TextEditingController(text: text);
  var k = kind;
  var pid = projectId;
  if (pid.isEmpty) {
    pid = s.projects.first.id;
    final low = text.toLowerCase();
    for (final p in s.projects) {
      if (p.name.trim().length >= 3 && low.contains(p.name.trim().toLowerCase())) {
        pid = p.id;
        break;
      }
    }
  }
  if (k.isEmpty) {
    final first = text.trim().split('\n').first.toLowerCase();
    k = (first.contains('عقد') || first.contains('contract') || first.contains('agreement')) ? 'contract' : 'proposal';
  }
  final ok = await showPopup<bool>(
    context,
    (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget chip(String t, bool on, VoidCallback f) => GestureDetector(
            onTap: f,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: on ? C.selFill : C.popupCell, borderRadius: BorderRadius.circular(13)),
              child: Text(t, style: inter(9.5, w: FontWeight.w700, color: on ? C.onSel : C.popupInk)),
            ),
          );
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('PASTE FULL TEXT', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 6),
        Text('Titles, numbering, lists and wording are kept as they are.', style: inter(10.5, color: C.muted)),
        const SizedBox(height: 12),
        if (kind.isEmpty) Wrap(spacing: 6, children: [chip('PROPOSAL', k == 'proposal', () => set(() => k = 'proposal')), chip('CONTRACT', k == 'contract', () => set(() => k = 'contract'))]),
        if (projectId.isEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final p in s.projects) chip(p.name.toUpperCase(), p.id == pid, () => set(() => pid = p.id))]),
        ],
        const SizedBox(height: 10),
        TField(controller: box, hint: 'Paste the text here', maxLines: 7, clearOnFocus: false),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx, false))),
          const SizedBox(width: 8),
          Expanded(child: PBtn('IMPORT', () => Navigator.pop(ctx, true), primary: true)),
        ]),
      ]);
    }),
  );
  final raw = box.text.trim();
  if (ok != true || raw.isEmpty) return false;
  final ar = DocImport.looksArabic(raw);
  final r = DocImport.parse(raw, ar: ar);
  if (r.sections.isEmpty) return false;
  final d = DocItem(id: s.newId(), kind: k, projectId: pid, title: r.title, lang: ar ? 'ar' : 'en', at: DateTime.now(), sections: r.sections);
  s.addDoc(d);
  if (context.mounted) Navigator.of(context).push(CupertinoPageRoute(builder: (_) => DocEditorPage(docId: d.id)));
  return true;
}

/// Edit the title and every section by hand (or by voice through the assistant), then send as PDF.
class DocEditorPage extends StatefulWidget {
  final String docId;
  const DocEditorPage({super.key, required this.docId});
  @override
  State<DocEditorPage> createState() => _DocEditorPageState();
}

class _DocEditorPageState extends State<DocEditorPage> {
  bool _busy = false;

  Future<void> _edit(AppState s, DocItem d, DocSection sec) async {
    await Navigator.of(context).push(CupertinoPageRoute(builder: (_) => SectionEditorPage(doc: d, sec: sec)));
    if (mounted) setState(() {});
  }

  Future<void> _share(AppState s, DocItem d) async {
    setState(() => _busy = true);
    try {
      await DocPdf.share(d, s);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not make the PDF ($e)')));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    DocItem? d;
    for (final x in s.allDocs) {
      if (x.id == widget.docId) d = x;
    }
    if (d == null) return const SubPage(title: 'DOCUMENT', children: []);
    final doc = d;
    final ar = doc.lang == 'ar';
    return SubPage(
      title: doc.kind == 'contract' ? 'CONTRACT' : 'PROPOSAL',
      sub: s.project(doc.projectId)?.name.toUpperCase() ?? '',
      actions: [
        SquareBtn(bg: C.limeBright, onTap: _busy ? null : () => _share(s, doc), child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.ios_share_rounded, size: 20, color: C.navy)),
      ],
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: GestureDetector(
            onTap: () async {
              final t = TextEditingController(text: doc.title);
              final ok = await showPopup<bool>(
                context,
                (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('TITLE', style: inter(22, w: FontWeight.w300)),
                  const SizedBox(height: 14),
                  TField(controller: t, hint: 'Title', clearOnFocus: false),
                  const SizedBox(height: 16),
                  PBtn('SAVE', () => Navigator.pop(ctx, true), primary: true),
                ]),
              );
              if (ok == true && t.text.trim().isNotEmpty) {
                doc.title = t.text.trim();
                s.touch();
              }
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              decoration: BoxDecoration(color: kNeo ? C.limeBright : C.navy, borderRadius: BorderRadius.circular(kNeo ? 34 : 26)),
              child: Directionality(
                textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: kNeo ? const Color(0xFF15161A) : C.lime,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      doc.kind == 'contract' ? (ar ? 'عقد اتفاق' : 'AGREEMENT') : (ar ? 'عرض سعر' : 'PROPOSAL'),
                      style: inter(9.5, w: FontWeight.w800, color: kNeo ? C.limeBright : C.navy),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    doc.title,
                    style: kNeo ? inter(26, w: FontWeight.w300, color: const Color(0xFF15161A), h: 1.15) : inter(20, w: FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${doc.sections.length} ${ar ? 'أقسام' : 'sections'}   ·   ${dPill(doc.at)}',
                    style: inter(10.5, w: FontWeight.w600, color: kNeo ? const Color(0xFF5B6812) : const Color(0xFFD8E4A8)),
                  ),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (int si = 0; si < doc.sections.length; si++)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Pressable(
              scale: 0.98,
              haptic: false,
              onTap: () => _edit(s, doc, doc.sections[si]),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                decoration: kNeo
                    ? BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(28))
                    : BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(24)),
                child: Directionality(
                  textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    kNeo
                        ? SizedBox(width: 40, child: Text('${si + 1}'.padLeft(2, '0'), style: inter(20, w: FontWeight.w300, color: C.limeInk)))
                        : Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: C.navy, shape: BoxShape.circle),
                            child: Text('${si + 1}', style: inter(10.5, w: FontWeight.w800, color: Colors.white)),
                          ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(kNeo ? doc.sections[si].title : doc.sections[si].title.toUpperCase(), style: kNeo ? inter(17, w: FontWeight.w300) : inter(11.5, w: FontWeight.w800, color: C.navy)),
                        const SizedBox(height: 6),
                        MdPreview(body: doc.sections[si].body, rtl: ar, maxLines: 7, style: inter(12.5, color: kNeo ? C.ink : const Color(0xFF2F3630), h: 1.4)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(26, 4, 20, 8),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final sec = DocSection(ar ? 'قسم جديد' : 'New section', '');
              doc.sections.add(sec);
              s.touch();
              _edit(s, doc, sec);
            },
            child: Text('+ ADD SECTION', style: inter(12.5, w: FontWeight.w700, color: C.ink)),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(26, 4, 26, 0),
          child: Text('Tip: ask the assistant by voice, e.g. "change the payment terms in the contract to 30% upfront".', style: inter(10, color: C.muted)),
        ),
      ],
    );
  }
}
