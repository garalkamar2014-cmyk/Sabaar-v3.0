import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../account.dart';
import '../config.dart';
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
              decoration: BoxDecoration(color: kNeo ? C.limeBright : C.navy, borderRadius: BorderRadius.circular(22)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.add_rounded, size: 20, color: kNeo ? const Color(0xFF15161A) : C.limeText),
                const SizedBox(width: 8),
                Text('BACK UP NOW', style: inter(13, w: FontWeight.w800, color: kNeo ? const Color(0xFF15161A) : C.limeText)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            Expanded(
              child: Pressable(
                onTap: () async {
                  try {
                    final dir = await getTemporaryDirectory();
                    final n = DateTime.now();
                    final f = File('${dir.path}/sabaar-backup-${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}.json');
                    await f.writeAsString(s.exportData());
                    await Share.shareXFiles([XFile(f.path)], subject: 'Sabaar backup');
                  } catch (e) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not share the file ($e)')));
                  }
                },
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(20)),
                  child: Text('SHARE BACKUP FILE', style: inter(10.5, w: FontWeight.w800, color: kNeo ? const Color(0xFF15161A) : C.ink)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Pressable(
                onTap: () async {
                  try {
                    final r = await FilePicker.platform.pickFiles(type: FileType.any);
                    final path = r?.files.single.path;
                    if (path == null) return;
                    if (!context.mounted) return;
                    final ok = await confirmPopup(context, 'Restore from this file?', 'RESTORE', warn: 'Your current data will be replaced. A backup of it is kept on this phone first.');
                    if (!ok) return;
                    final good = s.importData(await File(path).readAsString());
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(good ? 'Backup restored' : 'This is not a Sabaar backup file')));
                  } catch (e) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read the file ($e)')));
                  }
                },
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: C.teal, borderRadius: BorderRadius.circular(20)),
                  child: Text('RESTORE FROM FILE', style: inter(10.5, w: FontWeight.w800, color: kNeo ? Colors.white : C.ink)),
                ),
              ),
            ),
          ]),
        ),
        if (AppConfig.googleReady) ...[const SizedBox(height: 10), const _DriveBackup()],
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 6, 32, 0),
          child: Text('Send the file to yourself on Drive or WhatsApp. It is not encrypted, keep it private.', style: inter(9.5, color: C.muted)),
        ),
        const SizedBox(height: 10),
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
                              style: inter(8.5, w: FontWeight.w600, color: kNeo ? C.muted : C.ink),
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
                          child: Text('RESTORE', style: inter(10, w: FontWeight.w800, color: kNeo ? Colors.white : C.ink)),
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


/// Google Drive backup: signed in = back up and restore from the app's private Drive folder.
class _DriveBackup extends StatefulWidget {
  const _DriveBackup();
  @override
  State<_DriveBackup> createState() => _DriveBackupState();
}

class _DriveBackupState extends State<_DriveBackup> {
  bool busy = false;
  String msg = '';
  DateTime? last;

  @override
  void initState() {
    super.initState();
    Account.i.addListener(_r);
    _load();
  }

  @override
  void dispose() {
    Account.i.removeListener(_r);
    super.dispose();
  }

  void _r() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    if (!Account.i.signedIn) return;
    try {
      final d = await Account.i.lastBackup();
      if (mounted) setState(() => last = d);
    } catch (_) {}
  }

  Widget _btn(String t, Color bg, Color fg, VoidCallback f) => Expanded(
        child: Pressable(
          onTap: busy ? null : f,
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
            child: Text(t, style: inter(10.5, w: FontWeight.w800, color: fg)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final a = Account.i;
    final dark = const Color(0xFF15161A);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: cardDeco(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.cloud_rounded, size: 20, color: C.limeInk),
            const SizedBox(width: 8),
            Expanded(child: Text('GOOGLE DRIVE', style: inter(12, w: FontWeight.w800, color: C.ink))),
            if (busy) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          const SizedBox(height: 4),
          Text(
            a.signedIn ? '${a.email}${last == null ? '' : '  ·  ${tr('Last backup')}: ${last!.day}/${last!.month}/${last!.year}'}' : 'Keep a private copy in your own Google Drive. Only Sabaar can see it.',
            style: inter(10, color: C.muted),
          ),
          const SizedBox(height: 10),
          if (!a.signedIn)
            Row(children: [
              _btn('SIGN IN WITH GOOGLE', C.limeBright, dark, () async {
                setState(() => busy = true);
                final e = await a.signIn();
                if (mounted) setState(() {
                  busy = false;
                  msg = e ?? '';
                });
                _load();
              }),
            ])
          else
            Row(children: [
              _btn('BACK UP TO DRIVE', C.limeBright, dark, () async {
                setState(() {
                  busy = true;
                  msg = '';
                });
                final e = await a.backup(s.exportData());
                if (!mounted) return;
                setState(() {
                  busy = false;
                  msg = e ?? tr('Backed up to Google Drive');
                });
                if (e == null) _load();
              }),
              const SizedBox(width: 10),
              _btn('RESTORE FROM DRIVE', C.teal, kNeo ? Colors.white : C.ink, () async {
                final ok = await confirmPopup(context, 'Restore from Google Drive?', 'RESTORE', warn: 'Your current data will be replaced. A backup of it is kept on this phone first.');
                if (!ok) return;
                setState(() {
                  busy = true;
                  msg = '';
                });
                String m;
                try {
                  final t = await a.restore();
                  m = t == null ? tr('There is no backup on Google Drive yet') : (s.importData(t) ? tr('Backup restored') : tr('This is not a Sabaar backup file'));
                } catch (e) {
                  m = 'Could not read the backup. $e';
                }
                if (mounted) setState(() {
                  busy = false;
                  msg = m;
                });
              }),
            ]),
          if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg, style: inter(10.5, w: FontWeight.w600, color: C.ink))),
        ]),
      ),
    );
  }
}
