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

  static Future<void> schedule(int id, DateTime at, String taskId) async {
    if (kIsWeb) return;
    try {
      await _ch.invokeMethod('schedule', {'id': id, 'at': at.millisecondsSinceEpoch, 'taskId': taskId});
    } catch (_) {}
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
