import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
import 'models.dart';

/// Google sign-in plus the private "app data" folder of the user's Google Drive (used for backups).
/// The app can only see the one file it made, never the rest of the Drive.
class Account extends ChangeNotifier {
  static final Account i = Account._();
  Account._();

  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _file = 'sabaar_backup.json';

  final GoogleSignIn _gs = GoogleSignIn(
    scopes: const ['email', _scope],
    serverClientId: AppConfig.googleWebClientId.isEmpty ? null : AppConfig.googleWebClientId,
  );

  GoogleSignInAccount? user;
  String lastError = '';
  bool get signedIn => user != null;
  String get email => user?.email ?? '';
  String get name => user?.displayName ?? '';

  Future<void> init() async {
    try {
      user = await _gs.signInSilently();
    } catch (e) {
      lastError = '$e';
    }
    notifyListeners();
  }

  /// null when it worked, otherwise a short message
  Future<String?> signIn() async {
    try {
      final u = await _gs.signIn();
      if (u == null) return 'Sign-in was cancelled.';
      user = u;
      notifyListeners();
      return null;
    } catch (e) {
      lastError = '$e';
      return 'Google sign-in failed. $e';
    }
  }

  Future<void> signOut() async {
    try {
      await _gs.signOut();
    } catch (_) {}
    user = null;
    notifyListeners();
  }

  /// A fresh Google ID token for the Sabaar server (refreshed when it is about to expire).
  Future<String?> idToken() async {
    final u = user;
    if (u == null) return null;
    try {
      var a = await u.authentication;
      var t = a.idToken;
      if (t == null || _expiresSoon(t)) {
        await u.clearAuthCache();
        a = await u.authentication;
        t = a.idToken;
      }
      return t;
    } catch (e) {
      lastError = '$e';
      return null;
    }
  }

  bool _expiresSoon(String jwt) {
    try {
      final p = jwt.split('.')[1];
      final m = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(p)))) as Map<String, dynamic>;
      final exp = (m['exp'] as num).toInt() * 1000;
      return exp - DateTime.now().millisecondsSinceEpoch < 5 * 60 * 1000;
    } catch (_) {
      return true;
    }
  }

  // ───────────── Google Drive backup (private app folder)

  Future<Map<String, String>> _auth() async {
    final u = user;
    if (u == null) throw Exception('Not signed in');
    return u.authHeaders;
  }

  Future<({String id, DateTime? at})?> _find() async {
    final h = await _auth();
    final q = Uri.encodeQueryComponent("name='$_file' and trashed=false");
    final r = await http.get(Uri.parse('https://www.googleapis.com/drive/v3/files?spaces=appDataFolder&q=$q&fields=files(id,modifiedTime)&pageSize=1'), headers: h).timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) throw Exception('Drive said ${r.statusCode}');
    final files = (jsonDecode(utf8.decode(r.bodyBytes))['files'] as List);
    if (files.isEmpty) return null;
    final f = files.first as Map<String, dynamic>;
    return (id: f['id'] as String, at: DateTime.tryParse((f['modifiedTime'] ?? '') as String)?.toLocal());
  }

  /// When the Drive backup was last written (null = none yet)
  Future<DateTime?> lastBackup() async => (await _find())?.at;

  /// Saves [data] (the app's backup JSON) to Drive. Returns null when it worked.
  Future<String?> backup(String data) async {
    try {
      final h = await _auth();
      final found = await _find();
      if (found == null) {
        const b = 'sabaarBoundary7391';
        final body = '--$b\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
            '${jsonEncode({'name': _file, 'parents': ['appDataFolder']})}\r\n'
            '--$b\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$data\r\n--$b--';
        final r = await http
            .post(Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart'),
                headers: {...h, 'Content-Type': 'multipart/related; boundary=$b'}, body: utf8.encode(body))
            .timeout(const Duration(seconds: 60));
        if (r.statusCode != 200) return 'Drive said ${r.statusCode}';
      } else {
        final r = await http
            .patch(Uri.parse('https://www.googleapis.com/upload/drive/v3/files/${found.id}?uploadType=media'),
                headers: {...h, 'Content-Type': 'application/json; charset=UTF-8'}, body: utf8.encode(data))
            .timeout(const Duration(seconds: 60));
        if (r.statusCode != 200) return 'Drive said ${r.statusCode}';
      }
      return null;
    } catch (e) {
      return 'Could not reach Google Drive. $e';
    }
  }

  /// Once a week, when signed in and automatic backup is on, the backup also goes to Drive.
  Future<void> autoBackup(AppState s) async {
    if (!signedIn || !s.autoBackup) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final last = sp.getInt('sabaar_drive_last') ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - last < 7 * 24 * 3600 * 1000) return;
      if (s.allProjects.isEmpty && s.allInvoices.isEmpty) return;
      final e = await backup(s.exportData());
      if (e == null) await sp.setInt('sabaar_drive_last', now);
    } catch (_) {}
  }

  /// The backup text from Drive, or null when there is none. Throws on network trouble.
  Future<String?> restore() async {
    final h = await _auth();
    final found = await _find();
    if (found == null) return null;
    final r = await http.get(Uri.parse('https://www.googleapis.com/drive/v3/files/${found.id}?alt=media'), headers: h).timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) throw Exception('Drive said ${r.statusCode}');
    return utf8.decode(r.bodyBytes);
  }
}
