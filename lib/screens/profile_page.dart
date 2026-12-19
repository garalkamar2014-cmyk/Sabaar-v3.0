import 'dart:convert';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'sub_page.dart';
import '../l10n.dart';
import '../docs_service.dart';
import 'signature_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  Future<void> _pickDoc(BuildContext context, AppState s, bool cv) async {
    try {
      final r = await DocsService.pick(cv ? 'cv' : 'portfolio');
      if (r == null) return;
      final p = s.profile;
      if (cv) {
        if (p.cvPath.isNotEmpty && p.cvPath != r.path) DocsService.remove(p.cvPath);
        p.cvPath = r.path;
        p.cvName = r.name;
      } else {
        if (p.pfPath.isNotEmpty && p.pfPath != r.path) DocsService.remove(p.pfPath);
        p.pfPath = r.path;
        p.pfName = r.name;
      }
      s.touch();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not add the file ($e)')));
    }
  }

  Widget _docBlock(BuildContext context, AppState s, bool cv) {
    final p = s.profile;
    final path = cv ? p.cvPath : p.pfPath;
    final name = cv ? p.cvName : p.pfName;
    final has = DocsService.exists(path);
    final title = cv ? 'CV / Resume' : 'Portfolio';
    final subject = cv ? '${p.name} - CV' : '${p.name} - Portfolio';
    final ar = kLang == 'ar';
    final text = cv
        ? (ar ? 'مرحباً،\n\nمرفق سيرتي الذاتية.\n\n${p.name}' : 'Hello,\n\nPlease find my CV attached.\n\n${p.name}')
        : (ar ? 'مرحباً،\n\nمرفق ملف أعمالي.\n\n${p.name}' : 'Hello,\n\nPlease find my portfolio attached.\n\n${p.name}');
    return Column(children: [
      SettingRow(
        title: title,
        sub: has ? name : 'Upload a PDF or a document',
        trailing: Icon(has ? Icons.swap_horiz_rounded : Icons.upload_file_rounded, size: 20, color: C.fg),
        onTap: () => _pickDoc(context, s, cv),
      ),
      if (has)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
          child: ActionGrid([
            ActionTile(label: 'SEND', icon: Icons.send_rounded, bg: C.limeBright, onTap: () => DocsService.share([path], subject: subject, text: text)),
            ActionTile(label: 'SHARE', icon: Icons.ios_share_rounded, bg: C.tealSoft, onTap: () => DocsService.share([path])),
            ActionTile(
              label: 'REMOVE',
              icon: Icons.delete_outline_rounded,
              bg: C.dangerFill,
              fg: C.red,
              iconColor: C.red,
              onTap: () {
                DocsService.remove(path);
                if (cv) {
                  p.cvPath = '';
                  p.cvName = '';
                } else {
                  p.pfPath = '';
                  p.pfName = '';
                }
                s.touch();
              },
            ),
          ]),
        ),
    ]);
  }

  Future<void> _pickPhoto(BuildContext context, AppState s) async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      s.profile.avatar = base64Encode(bytes);
      s.touch();
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the gallery')));
    }
  }

  Future<void> _pickLogo(BuildContext context, AppState s) async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, maxHeight: 600);
      if (x == null) return;
      s.profile.logo = base64Encode(await x.readAsBytes());
      s.touch();
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the gallery')));
    }
  }

  Future<void> _edit(BuildContext context, AppState s, String title, String value, void Function(String) set, {TextInputType? kb}) async {
    final r = await promptText(context, title: title, initial: value, keyboard: kb);
    if (r == null) return;
    set(r.trim());
    s.touch();
  }

  Widget _field(BuildContext context, AppState s, String label, String value, String title, void Function(String) set, {TextInputType? kb}) {
    return SettingRow(
      title: label,
      sub: value.isEmpty ? 'Tap to add' : (kb == TextInputType.phone ? ltr(value) : value),
      trailing: Icon(Icons.edit_rounded, size: 17, color: C.fg),
      onTap: () => _edit(context, s, title, value, set, kb: kb),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.profile;
    final parts = p.name.trim().split(RegExp(r'\s+'));
    var ini = parts.map((e) => e.isEmpty ? '' : e[0]).take(2).join().toUpperCase();
    if (ini.isEmpty) ini = 'S';
    return SubPage(
      title: 'PROFILE',
      sub: p.name.isEmpty ? null : p.name.toUpperCase(),
      children: [
        Center(
          child: Pressable(
            onTap: () => _pickPhoto(context, s),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  alignment: Alignment.center,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: C.navy,
                    borderRadius: BorderRadius.circular(36),
                    boxShadow: [BoxShadow(color: C.sh(0x33), blurRadius: 10, offset: const Offset(0, 4))],
                  ),
                  child: p.photo != null
                      ? undark(Image.memory(p.photo!, width: 104, height: 104, fit: BoxFit.cover, gaplessPlayback: true))
                      : Text(ini, style: inter(34, w: FontWeight.w800, color: C.cream)),
                ),
                PositionedDirectional(
                  end: -6,
                  bottom: -6,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.photo_camera_rounded, size: 18, color: C.navy),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (p.photo != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Center(
              child: GestureDetector(
                onTap: () {
                  p.avatar = '';
                  s.touch();
                },
                child: Text('REMOVE PHOTO', style: inter(10, w: FontWeight.w700, color: C.muted)),
              ),
            ),
          ),
        const SizedBox(height: 22),
        _field(context, s, 'Full name', p.name, 'FULL NAME', (v) => p.name = v),
        _field(context, s, 'Job title', p.title, 'JOB TITLE', (v) => p.title = v),
        _field(context, s, 'Email', p.email, 'EMAIL', (v) => p.email = v, kb: TextInputType.emailAddress),
        _field(context, s, 'Phone', p.phone, 'PHONE', (v) => p.phone = v, kb: TextInputType.phone),
        _field(context, s, 'City, country', p.city, 'CITY, COUNTRY', (v) => p.city = v),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 6, 32, 14),
          child: Text('These details appear on the invoices you send.', style: inter(9.5, color: C.muted)),
        ),
        sectionLabel('INVOICE DETAILS'),
        SettingRow(
          title: 'Logo',
          sub: p.logo.isEmpty ? 'Shown at the top of your invoices' : 'Tap to change',
          trailing: p.logoBytes == null
              ? Icon(Icons.image_rounded, size: 18, color: C.fg)
              : SizedBox(width: 44, height: 28, child: undark(Image.memory(p.logoBytes!, fit: BoxFit.contain))),
          onTap: () => _pickLogo(context, s),
        ),
        if (p.logo.isNotEmpty)
          SettingRow(
            title: 'Remove logo',
            danger: true,
            onTap: () {
              p.logo = '';
              s.touch();
            },
          ),
        SettingRow(
          title: 'Signature',
          sub: p.sig.isEmpty ? 'Draw it once, shown on contracts and proposals' : 'Tap to draw it again',
          trailing: p.sigBytes == null
              ? Icon(Icons.draw_rounded, size: 19, color: C.fg)
              : Container(
                  width: 58,
                  height: 32,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                  child: Image.memory(p.sigBytes!, fit: BoxFit.contain),
                ),
          onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const SignaturePage())),
        ),
        SettingRow(
          title: 'Payment details',
          sub: p.payInfo.isEmpty ? 'Bank account, IBAN, wallet ... (shown on invoices)' : p.payInfo.replaceAll('\n', '  ·  '),
          trailing: Icon(Icons.edit_rounded, size: 17, color: C.fg),
          onTap: () async {
            final r = await promptText(context, title: 'PAYMENT DETAILS', initial: p.payInfo, hint: 'Bank, account number, IBAN ...', maxLines: 5);
            if (r == null) return;
            p.payInfo = r.trim();
            s.touch();
          },
        ),
        sectionLabel('CV & PORTFOLIO'),
        _docBlock(context, s, true),
        _docBlock(context, s, false),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 0, 32, 14),
          child: Text('Send them to a client, or attach them to a price offer.', style: inter(9.5, color: C.muted)),
        ),
        SettingRow(
          title: 'Default notes',
          sub: p.terms.isEmpty ? 'Terms or a thank-you line for new invoices' : p.terms.replaceAll('\n', '  ·  '),
          trailing: Icon(Icons.edit_rounded, size: 17, color: C.fg),
          onTap: () async {
            final r = await promptText(context, title: 'DEFAULT NOTES', initial: p.terms, hint: 'Payment terms, thank you ...', maxLines: 5);
            if (r == null) return;
            p.terms = r.trim();
            s.touch();
          },
        ),
      ],
    );
  }
}
