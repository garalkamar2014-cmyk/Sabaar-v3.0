import 'dart:convert';
import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'sub_page.dart';
import '../l10n.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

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
      trailing: Icon(Icons.edit_rounded, size: 17, color: C.navy),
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
              ? Icon(Icons.image_rounded, size: 18, color: C.navy)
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
          title: 'Payment details',
          sub: p.payInfo.isEmpty ? 'Bank account, IBAN, wallet ... (shown on invoices)' : p.payInfo.replaceAll('\n', '  ·  '),
          trailing: Icon(Icons.edit_rounded, size: 17, color: C.navy),
          onTap: () async {
            final r = await promptText(context, title: 'PAYMENT DETAILS', initial: p.payInfo, hint: 'Bank, account number, IBAN ...', maxLines: 5);
            if (r == null) return;
            p.payInfo = r.trim();
            s.touch();
          },
        ),
        SettingRow(
          title: 'Default notes',
          sub: p.terms.isEmpty ? 'Terms or a thank-you line for new invoices' : p.terms.replaceAll('\n', '  ·  '),
          trailing: Icon(Icons.edit_rounded, size: 17, color: C.navy),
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
