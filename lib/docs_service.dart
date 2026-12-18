import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// CV / portfolio files kept inside the app, so they can be sent or shared from the profile
/// and attached to price offers.
class DocsService {
  /// Lets the user pick a file and copies it into the app. Returns (path, display name) or null.
  static Future<({String path, String name})?> pick(String kind, {bool any = false}) async {
    final r = await FilePicker.platform.pickFiles(
      type: any ? FileType.any : FileType.custom,
      allowedExtensions: any ? null : const ['pdf', 'doc', 'docx', 'ppt', 'pptx', 'zip', 'png', 'jpg', 'jpeg'],
    );
    if (r == null || r.files.isEmpty) return null;
    final f = r.files.first;
    final src = f.path;
    if (src == null) return null;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/${any ? 'project_files' : 'profile_docs'}');
    await dir.create(recursive: true);
    final clean = f.name.replaceAll(RegExp(r'[^\w\.\- ]'), '_');
    final dest = '${dir.path}/${kind}_$clean';
    await File(src).copy(dest);
    return (path: dest, name: f.name);
  }

  static Future<void> remove(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static bool exists(String path) => path.isNotEmpty && File(path).existsSync();

  /// Opens the share sheet with the files (an email app shows up there too).
  static Future<void> share(List<String> paths, {String? subject, String? text}) async {
    final files = [for (final p in paths) if (exists(p)) XFile(p)];
    if (files.isEmpty) return;
    await Share.shareXFiles(files, subject: subject, text: text);
  }
}
