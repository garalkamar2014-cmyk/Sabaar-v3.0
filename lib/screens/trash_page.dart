import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'sub_page.dart';
import '../l10n.dart';

class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  int _daysLeft(Project p) {
    final left = kTrashDays - DateTime.now().difference(p.deletedAt ?? DateTime.now()).inDays;
    return left < 0 ? 0 : left;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = s.trash..sort((a, b) => (b.deletedAt ?? DateTime(2000)).compareTo(a.deletedAt ?? DateTime(2000)));
    return SubPage(
      title: 'TRASH',
      sub: 'KEPT FOR $kTrashDays DAYS',
      actions: [
        if (list.isNotEmpty)
          SquareBtn(
            bg: C.cream,
            onTap: () async {
              final ok = await confirmPopup(context, 'Empty the trash?', 'EMPTY', warn: 'All ${list.length} projects in the trash will be deleted for good.');
              if (ok) s.emptyTrash();
            },
            child: Icon(Icons.delete_forever_rounded, size: 21, color: C.navy),
          ),
      ],
      children: [
        if (list.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 40), child: EmptyState())
        else
          for (int i = 0; i < list.length; i++)
            Reveal(
              index: i,
              child: Container(
                margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 12),
                padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 14, 14),
                decoration: cardDeco(25),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(list[i].name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(16, w: FontWeight.w700, color: C.ink, ls: -0.2)),
                    const SizedBox(height: 2),
                    Text(
                      '${list[i].client.isEmpty ? 'NO CLIENT' : list[i].client.toUpperCase()}  ·  ${_daysLeft(list[i])} DAYS LEFT',
                      style: inter(9.5, color: C.ink),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: _Act(
                          'RESTORE',
                          C.teal,
                          C.ink,
                          () => s.restoreProject(list[i]),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _Act('DELETE FOREVER', C.navy, Colors.white, () async {
                          final ok = await confirmPopup(context, 'Delete for good?', 'DELETE', warn: '"${list[i].name}" with its tasks and invoices will be gone for good.');
                          if (ok) s.purgeProject(list[i]);
                        }),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 6, 32, 0),
          child: Text('Deleted projects stay here for $kTrashDays days, then they are removed automatically.', style: inter(9.5, color: C.muted)),
        ),
      ],
    );
  }
}

class _Act extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;
  const _Act(this.text, this.bg, this.fg, this.onTap);
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
          child: Text(text, style: inter(10.5, w: FontWeight.w800, color: fg)),
        ),
      );
}
