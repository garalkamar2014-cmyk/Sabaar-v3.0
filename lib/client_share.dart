import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'account.dart';
import 'config.dart';
import 'dialogs.dart';
import 'l10n.dart';
import 'models.dart';
import 'portal.dart';
import 'theme.dart';
import 'widgets.dart';

/// A live page for the client: the page is rebuilt and sent to the Sabaar server whenever the project changes,
/// and the client keeps one fixed link.
class ClientShare {
  static final ClientShare i = ClientShare._();
  ClientShare._();

  static const _pref = 'sabaar_shares';
  AppState? _s;
  Timer? _t;
  final Map<String, ({String token, String key})> _m = {};
  final Map<String, int> _last = {};

  bool isLive(String projectId) => _m.containsKey(projectId);
  String urlOf(String projectId) => '${AppConfig.workerUrl}/c/${_m[projectId]?.token ?? ''}';

  Future<void> attach(AppState s) async {
    _s = s;
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_pref);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        j.forEach((k, v) => _m[k] = (token: (v as List)[0] as String, key: v[1] as String));
      }
    } catch (_) {}
    s.addListener(_changed);
    if (_m.isNotEmpty) _changed();
  }

  Future<void> _save() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_pref, jsonEncode({for (final e in _m.entries) e.key: [e.value.token, e.value.key]}));
    } catch (_) {}
  }

  void _changed() {
    if (_m.isEmpty || !Account.i.signedIn) return;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 20), () async {
      for (final id in _m.keys.toList()) {
        await _push(id);
      }
    });
  }

  static String _rand(int n) {
    const c = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random.secure();
    return List.generate(n, (_) => c[r.nextInt(c.length)]).join();
  }

  Future<String?> _push(String projectId, {bool force = false}) async {
    final s = _s;
    final sh = _m[projectId];
    if (s == null || sh == null) return 'No page';
    final p = s.project(projectId);
    if (p == null) return null;
    final html = buildPortalHtml(s, p, ar: kLang == 'ar', live: true);
    final h = html.hashCode;
    if (!force && _last[projectId] == h) return null;
    final tok = await Account.i.idToken();
    if (tok == null) return 'Please sign in with Google again.';
    try {
      final r = await http
          .put(Uri.parse('${AppConfig.workerUrl}/share/${sh.token}'),
              headers: {'Authorization': 'Bearer $tok', 'X-Edit-Key': sh.key, 'Content-Type': 'text/html; charset=utf-8'}, body: utf8.encode(html))
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        _last[projectId] = h;
        return null;
      }
      if (r.statusCode == 429) return 'You reached the limit of live pages.';
      return 'The server said ${r.statusCode}';
    } catch (_) {
      return 'Could not reach the server. Check your internet.';
    }
  }

  Future<String?> start(String projectId) async {
    if (!Account.i.signedIn) return 'Sign in with Google first.';
    _m[projectId] = (token: _rand(28), key: _rand(32));
    final e = await _push(projectId, force: true);
    if (e != null) {
      _m.remove(projectId);
      return e;
    }
    await _save();
    return null;
  }

  Future<void> stop(String projectId) async {
    final sh = _m.remove(projectId);
    _last.remove(projectId);
    await _save();
    if (sh == null) return;
    try {
      final tok = await Account.i.idToken();
      if (tok == null) return;
      await http.delete(Uri.parse('${AppConfig.workerUrl}/share/${sh.token}'), headers: {'Authorization': 'Bearer $tok', 'X-Edit-Key': sh.key}).timeout(const Duration(seconds: 20));
    } catch (_) {}
  }
}

/// The "Client page" button: a live link when the server and Google sign-in are set up, otherwise a one-time file.
Future<void> openClientPage(BuildContext context, Project p) async {
  final s = context.read<AppState>();
  final cs = ClientShare.i;
  if (!AppConfig.hosted || !AppConfig.googleReady) return shareClientPortal(context, p);
  if (!Account.i.signedIn) {
    final ok = await confirmPopup(context, 'Sign in for a live page?', 'SIGN IN', warn: 'A live page updates by itself and keeps one link for your client. It needs your Google account. Without it you can still send a one-time file.');
    if (!context.mounted) return;
    if (ok) {
      final e = await Account.i.signIn();
      if (e != null) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e)));
        return;
      }
      s.touch();
    } else {
      return shareClientPortal(context, p);
    }
  }
  if (!context.mounted) return;
  if (!cs.isLive(p.id)) {
    final go = await showPopup<bool>(
      context,
      (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('LIVE CLIENT PAGE', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 8),
        Text('Your client gets one link. The page shows this project\'s progress, tasks, quotes, invoices and payment details, and it updates by itself whenever you change something here. You can stop sharing at any time.', style: inter(11.5, color: C.muted, h: 1.4)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx, false))),
          const SizedBox(width: 8),
          Expanded(child: PBtn('CREATE LINK', () => Navigator.pop(ctx, true), primary: true)),
        ]),
        const SizedBox(height: 10),
        Center(
          child: GestureDetector(
            onTap: () {
              Navigator.pop(ctx, false);
              shareClientPortal(context, p);
            },
            child: Padding(padding: const EdgeInsets.all(6), child: Text('OR SEND A ONE-TIME FILE', style: inter(10.5, w: FontWeight.w700, color: C.muted))),
          ),
        ),
      ]),
    );
    if (go != true) return;
    final e = await cs.start(p.id);
    if (!context.mounted) return;
    if (e != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e)));
      return;
    }
  }
  if (!context.mounted) return;
  final url = cs.urlOf(p.id);
  final act = await showPopup<String>(
    context,
    (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('CLIENT LINK', style: inter(22, w: FontWeight.w300)),
      const SizedBox(height: 10),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(14)),
        child: Text(url, style: inter(11, color: C.popupInk)),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: PBtn('COPY', () => Navigator.pop(ctx, 'copy'))),
        const SizedBox(width: 8),
        Expanded(child: PBtn('SHARE', () => Navigator.pop(ctx, 'share'), primary: true)),
      ]),
      const SizedBox(height: 8),
      PBtn('STOP SHARING', () => Navigator.pop(ctx, 'stop'), danger: true),
    ]),
  );
  if (act == 'copy') {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Link copied'))));
  } else if (act == 'share') {
    await Share.share(url, subject: p.name);
  } else if (act == 'stop') {
    await cs.stop(p.id);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('The page is no longer shared'))));
  }
}
