import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'project_screen.dart';
import 'sub_page.dart';

/// Magnifier button that opens the search page.
class SearchBtn extends StatelessWidget {
  const SearchBtn({super.key});
  @override
  Widget build(BuildContext context) => SquareBtn(
        onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const SearchPage())),
        child: Icon(Icons.search_rounded, size: 20, color: C.navy),
      );
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final ctl = TextEditingController();
  String q = '';

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  bool _hit(String text) => text.toLowerCase().contains(q);

  Widget _row(IconData icon, String title, String sub, VoidCallback onTap) => Pressable(
        scale: 0.98,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 9),
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 14, 10),
          decoration: cardDeco(20),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 17, color: C.cream),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(13, w: FontWeight.w600, color: C.ink)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(9.5, color: C.muted)),
              ]),
            ),
          ]),
        ),
      );

  void _openProject(String id) => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => ProjectScreen(id: id)));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final projects = <Widget>[];
    final tasks = <Widget>[];
    final docs = <Widget>[];
    final clients = <Widget>[];
    if (q.isNotEmpty) {
      for (final p in s.projects) {
        if (_hit(p.name) || _hit(p.client)) {
          projects.add(_row(Icons.folder_rounded, p.name.toUpperCase(), p.client, () => _openProject(p.id)));
        }
        for (final t in p.tasks) {
          if (_hit(t.name) || _hit(t.desc)) {
            tasks.add(_row(t.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, t.name, p.name, () => _openProject(p.id)));
          }
        }
      }
      for (final i in [...s.invoices, ...s.quotes]) {
        final p = s.project(i.projectId);
        if (_hit(i.code) || _hit(i.code.replaceAll(RegExp(r'[#Q-]'), '')) || _hit(p?.name ?? '') || _hit(p?.client ?? '')) {
          final st = invStatus(i, s.today).label;
          docs.add(_row(i.quote ? Icons.request_quote_rounded : Icons.receipt_long_rounded, '${i.code}  ·  ${p?.name ?? ''}',
              '${tr(st)}  ·  ${money(i.total)} ${i.cur}', () => showInvoicePopup(context, i.id)));
        }
      }
      for (final c in s.clients) {
        if (_hit(c.name) || _hit(c.email) || _hit(c.phone)) {
          clients.add(_row(Icons.person_rounded, c.name, c.city, () async {
            final r = await showClientForm(context, edit: c);
            if (r != null) s.touch();
          }));
        }
      }
    }
    final none = q.isNotEmpty && projects.isEmpty && tasks.isEmpty && docs.isEmpty && clients.isEmpty;

    return SubPage(
      title: 'SEARCH',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: cardDeco(22),
            child: Row(children: [
              Icon(Icons.search_rounded, size: 20, color: C.muted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: ctl,
                  autofocus: true,
                  onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
                  style: inter(14, color: C.ink),
                  cursorColor: C.navy,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: tr('Search projects, tasks, invoices, clients'),
                    hintStyle: inter(13, color: C.muted),
                    contentPadding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
              if (q.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() {
                    ctl.clear();
                    q = '';
                  }),
                  child: Icon(Icons.close_rounded, size: 18, color: C.muted),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 18),
        if (q.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text('Type a name, a client, a task or an invoice number.', style: inter(10.5, color: C.muted)),
          ),
        if (none) const Padding(padding: EdgeInsets.only(top: 30), child: EmptyState()),
        if (projects.isNotEmpty) ...[sectionLabel('PROJECTS'), ...projects],
        if (tasks.isNotEmpty) ...[sectionLabel('TASKS'), ...tasks],
        if (docs.isNotEmpty) ...[sectionLabel('INVOICES AND QUOTES'), ...docs],
        if (clients.isNotEmpty) ...[sectionLabel('CLIENTS'), ...clients],
      ],
    );
  }
}
