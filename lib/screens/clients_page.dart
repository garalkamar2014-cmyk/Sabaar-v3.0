import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'sub_page.dart';
import '../l10n.dart';

class ClientsPage extends StatelessWidget {
  const ClientsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = [...s.clients]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return SubPage(
      title: 'CLIENTS',
      sub: '${list.length} ${list.length == 1 ? 'CLIENT' : 'CLIENTS'}',
      actions: [
        SquareBtn(
          bg: C.limeBright,
          onTap: () async {
            final c = await showClientForm(context);
            if (c != null) s.touch();
          },
          child: Icon(Icons.person_add_alt_1_rounded, size: 20, color: C.navy),
        ),
      ],
      children: [
        if (list.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 40), child: EmptyState())
        else
          for (int i = 0; i < list.length; i++)
            Reveal(
              index: i,
              child: SwipeDelete(
                itemKey: 'client_${list[i].id}',
                title: 'Delete this client?',
                warn: 'Projects of "${list[i].name}" will stay but lose their client details.',
                onDelete: () => s.deleteClient(list[i].id),
                child: _ClientCard(c: list[i], projects: s.projectsOfClient(list[i].id)),
              ),
            ),
      ],
    );
  }
}

class _ClientCard extends StatelessWidget {
  final Client c;
  final int projects;
  const _ClientCard({required this.c, required this.projects});

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    Widget line(IconData i, String t) => t.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Row(children: [
              Icon(i, size: 12, color: C.ink),
              const SizedBox(width: 6),
              Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(10.5, w: FontWeight.w300, color: C.ink))),
            ]),
          );
    return Pressable(
      scale: 0.98,
      haptic: false,
      onTap: () async {
        final r = await showClientForm(context, edit: c);
        if (r != null) s.touch();
      },
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 14, 14),
        decoration: cardDeco(25),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(16, w: FontWeight.w700, color: C.ink, ls: -0.2)),
                  line(Icons.mail_outline_rounded, c.email),
                  line(Icons.phone_outlined, ltr(c.phone)),
                  line(Icons.place_outlined, c.city),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(children: [
              Container(
                width: 34,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(10)),
                child: Text('$projects', style: inter(13, w: FontWeight.w700, color: C.limeText)),
              ),
              const SizedBox(height: 3),
              Text('PROJECTS', style: inter(7, w: FontWeight.w700, color: C.ink)),
            ]),
          ],
        ),
      ),
    );
  }
}
