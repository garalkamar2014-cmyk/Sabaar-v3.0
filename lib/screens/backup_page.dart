import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'sub_page.dart';
import '../l10n.dart';

class BackupPage extends StatelessWidget {
  const BackupPage({super.key});

  String _when(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${monthShort[d.month - 1]} ${d.day}, ${d.year}  ·  $h:$m ${tr(d.hour >= 12 ? 'PM' : 'AM')}';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = s.backups;
    return SubPage(
      title: 'BACKUP',
      sub: '${list.length} ${list.length == 1 ? 'BACKUP' : 'BACKUPS'} ON THIS PHONE',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Pressable(
            onTap: () {
              s.createBackup();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup saved on this phone')));
            },
            child: Container(
              height: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(22)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.add_rounded, size: 20, color: C.limeText),
                const SizedBox(width: 8),
                Text('BACK UP NOW', style: inter(13, w: FontWeight.w800, color: C.limeText)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 14),
        SettingRow(
          title: 'Weekly automatic backup',
          sub: 'Keeps your last 5 automatic backups',
          trailing: MiniSwitch(value: s.autoBackup, onChanged: s.setAutoBackup),
        ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 30), child: EmptyState())
        else
          for (int i = 0; i < list.length; i++)
            Reveal(
              index: i,
              child: SwipeDelete(
                itemKey: 'bk_${list[i].id}',
                title: 'Delete this backup?',
                warn: 'The backup from ${_when(list[i].at)} will be deleted.',
                onDelete: () => s.deleteBackup(list[i]),
                child: Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 14, 14),
                  decoration: cardDeco(25),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_when(list[i].at), style: inter(13, w: FontWeight.w700, color: C.ink)),
                            const SizedBox(height: 3),
                            Text(
                              '${list[i].auto ? 'AUTO' : 'MANUAL'}  ·  ${list[i].projects} PROJECTS  ·  ${list[i].invoices} INVOICES  ·  ${list[i].sizeKb.toStringAsFixed(0)} KB',
                              style: inter(8.5, w: FontWeight.w600, color: C.ink),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Pressable(
                        onTap: () async {
                          final ok = await confirmPopup(context, 'Restore this backup?', 'RESTORE', warn: 'Your current data will be replaced by this backup. Back up first if you want to keep it.');
                          if (ok) {
                            s.restoreBackup(list[i]);
                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup restored')));
                          }
                        },
                        child: Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: C.teal, borderRadius: BorderRadius.circular(12)),
                          child: Text('RESTORE', style: inter(10, w: FontWeight.w800, color: C.ink)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 14, 32, 0),
          child: Text('Backups are stored on this phone. Swipe a backup to delete it.', style: inter(9.5, color: C.muted)),
        ),
      ],
    );
  }
}
