import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'models.dart';
import 'theme.dart';
import 'l10n.dart';

const _ch = MethodChannel('sabaar/alarm');

/// Pushes the home screen widget text and the phone calendar events whenever data changes.
class DeviceSync {
  static Timer? _t;
  static String _lastSig = '';

  static void push(AppState s) {
    if (kIsWeb) return;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 3), () => _run(s));
  }

  static Future<void> _run(AppState s) async {
    try {
      final ar = kLang == 'ar';
      final today = s.today;
      final tasks = <String>[];
      for (final p in s.projects) {
        for (final t in p.tasks) {
          if (!t.done && !t.due.isAfter(today)) tasks.add(t.name);
        }
      }
      final late = s.allInvoices.where((i) => i.spaceId == s.currentSpace && i.overdueOn(today)).length;
      String line(int i) => i < tasks.length ? '• ${tasks[i]}' : '';
      await _ch.invokeMethod('widgetUpdate', {
        'title': ar ? 'صبّار · النهاردة' : 'SABAAR · TODAY',
        'l1': tasks.isEmpty ? (ar ? 'مفيش مهام مستعجلة ✓' : 'Nothing urgent today ✓') : line(0),
        'l2': line(1),
        'l3': tasks.length > 3 ? (ar ? '+${tasks.length - 2} مهام أخرى' : '+${tasks.length - 2} more') : line(2),
        'foot': late > 0 ? (ar ? '$late فواتير متأخرة' : '$late OVERDUE ${late == 1 ? 'INVOICE' : 'INVOICES'}') : '',
      });
      if (s.calSync) await syncCalendar(s);
    } catch (_) {}
  }

  static List<Map<String, dynamic>> _events(AppState s) {
    final out = <Map<String, dynamic>>[];
    int utc(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch;
    for (final p in s.projects) {
      if (p.status == PStatus.done) continue;
      out.add({'title': '${kLang == 'ar' ? 'تسليم' : 'Deadline'}: ${p.name}', 'start': utc(p.due), 'allDay': true, 'desc': p.client});
      for (final t in p.tasks) {
        if (t.done) continue;
        final tm = t.timeMin;
        if (tm != null) {
          final at = DateTime(t.due.year, t.due.month, t.due.day, tm ~/ 60, tm % 60);
          out.add({'title': t.name, 'start': at.millisecondsSinceEpoch, 'allDay': false, 'desc': p.name});
        } else {
          out.add({'title': t.name, 'start': utc(t.due), 'allDay': true, 'desc': p.name});
        }
      }
    }
    for (final i in s.allInvoices) {
      if (i.spaceId != s.currentSpace || i.quote || i.paid) continue;
      out.add({'title': '${kLang == 'ar' ? 'استحقاق فاتورة' : 'Invoice due'} ${i.code}', 'start': utc(i.due), 'allDay': true, 'desc': '${i.balance.toStringAsFixed(0)} ${i.cur}'});
    }
    return out.take(300).toList();
  }

  /// Returns the number of events written, -2 when the permission is missing, -1 when no calendar exists.
  static Future<int> syncCalendar(AppState s) async {
    if (kIsWeb) return 0;
    final ev = _events(s);
    final sig = '${ev.length}|${ev.map((e) => '${e['title']}${e['start']}').join().hashCode}';
    if (sig == _lastSig) return ev.length;
    final n = await _ch.invokeMethod('calendarSync', {'events': ev});
    if (n is int && n >= 0) _lastSig = sig;
    return n is int ? n : 0;
  }

  static Future<bool> askCalendar() async {
    if (kIsWeb) return false;
    try {
      return (await _ch.invokeMethod('calendarRequest')) == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearCalendar() async {
    _lastSig = '';
    try {
      await _ch.invokeMethod('calendarClear');
    } catch (_) {}
  }
}

/// Asks for the phone's own PIN / pattern / fingerprint through Android's confirm-credential screen.
class AppLock {
  /// 'ok' | 'fail' | 'none' (no screen lock on this phone)
  static Future<String> authenticate() async {
    if (kIsWeb) return 'ok';
    try {
      final r = await _ch.invokeMethod('authenticate', {'title': 'Sabaar', 'desc': kLang == 'ar' ? 'افتح التطبيق' : 'Unlock Sabaar'});
      return '$r';
    } catch (_) {
      return 'fail';
    }
  }
}

/// Covers the app until the phone's screen lock is confirmed (at start and after being away).
class LockOverlay extends StatefulWidget {
  const LockOverlay({super.key});
  @override
  State<LockOverlay> createState() => _LockOverlayState();
}

class _LockOverlayState extends State<LockOverlay> with WidgetsBindingObserver {
  bool locked = false;
  bool authing = false;
  DateTime? left;
  bool first = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = context.read<AppState>();
      if (s.appLock) {
        setState(() => locked = true);
        _auth();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (authing || !mounted) return;
    final s = context.read<AppState>();
    if (!s.appLock) return;
    if (st == AppLifecycleState.paused) {
      left = DateTime.now();
    } else if (st == AppLifecycleState.resumed) {
      final l = left;
      if (l != null && DateTime.now().difference(l).inSeconds >= s.lockAfterSec) {
        setState(() => locked = true);
        _auth();
      }
      left = null;
    }
  }

  Future<void> _auth() async {
    if (authing) return;
    authing = true;
    final r = await AppLock.authenticate();
    // let the lifecycle events of the system screen pass before listening again
    await Future.delayed(const Duration(milliseconds: 600));
    authing = false;
    if (!mounted) return;
    if (r == 'ok' || r == 'none') setState(() => locked = false);
  }

  @override
  Widget build(BuildContext context) {
    final on = context.select<AppState, bool>((s) => s.appLock);
    if (!on || !locked) return const SizedBox.shrink();
    return Material(
      color: C.navy,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.lock_rounded, size: 46, color: C.limeBright),
          const SizedBox(height: 16),
          Text('SABAAR', style: inter(22, w: FontWeight.w800, color: Colors.white)),
          const SizedBox(height: 22),
          GestureDetector(
            onTap: _auth,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 14),
              decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(22)),
              child: Text('UNLOCK', style: inter(13, w: FontWeight.w800, color: C.navy)),
            ),
          ),
        ]),
      ),
    );
  }
}
