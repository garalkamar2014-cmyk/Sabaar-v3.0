import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Exact alarms handled by a small Android receiver that brings Sabaar to the front
/// (wakes the screen, shows over the lock screen and, with "Appear on top", over other apps).
class NativeAlarm {
  static const _ch = MethodChannel('sabaar/alarm');

  static Future<void> clear() async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('clear');
    } catch (_) {}
  }

  static Future<void> schedule(int id, DateTime at, String taskId,
      {String name = '', String project = '', String timeLabel = '', bool ar = false, List<String>? labels, List<String>? chips}) async {
    if (kIsWeb) return;
    String two(int n) => n.toString().padLeft(2, '0');
    final l = labels ?? const ['TASK REMINDER', 'SNOOZE FOR', 'SNOOZE', 'DISMISS', 'OPEN SABAAR'];
    try {
      await _ch.invokeMethod('schedule', {
        'id': id,
        'at': at.millisecondsSinceEpoch,
        'taskId': taskId,
        'name': name,
        'project': project,
        'time': timeLabel.isEmpty ? '${two(at.hour)}:${two(at.minute)}' : timeLabel,
        'ar': ar,
        'lTitle': l[0],
        'lSnoozeFor': l[1],
        'lSnooze': l[2],
        'lDismiss': l[3],
        'lOpen': l[4],
        'chips': chips ?? const ['5 M', '10 M', '30 M', '1 H'],
      });
    } catch (_) {}
  }

  /// Things done on the floating card while the app was closed: "taskId|snooze|untilMs" or "taskId|dismiss|0".
  static Future<List<String>> takeActions() async {
    if (kIsWeb) return [];
    try {
      final r = await _ch.invokeMethod('takeActions');
      return (r as List?)?.map((e) => '$e').toList() ?? [];
    } catch (_) {
      return [];
    }
  }

  static Future<bool> canOverlay() async {
    if (kIsWeb) return false;
    try {
      return (await _ch.invokeMethod('canOverlay')) == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openOverlaySettings() async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('openOverlaySettings');
    } catch (_) {}
  }

  static Future<void> openAppSettings() async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('openAppSettings');
    } catch (_) {}
  }
}
