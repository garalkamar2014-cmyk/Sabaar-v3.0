import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';
import 'models.dart';
import 'notifier.dart';
import 'native_alarm.dart';
import 'screens/project_screen.dart';
import 'theme.dart';

class ReminderItem {
  final String taskId, taskName, projectId, projectName, key;
  final DateTime at;
  ReminderItem(this.taskId, this.taskName, this.projectId, this.projectName, this.key, this.at);
}

/// Timed tasks that come due while the app is open show a half-page card on top of every screen
/// (dismiss or snooze). When the app is closed the normal phone notification does the same job,
/// and tapping it opens the same card.
class Reminders extends ChangeNotifier {
  static final Reminders i = Reminders();
  static const _prefsKey = 'sabaar_reminders';

  ReminderItem? current;
  final List<ReminderItem> _queue = [];
  final Map<String, int> snoozes = {}; // task id -> when it should ring again (ms)
  final Set<String> handled = {};
  final Set<String> _shown = {};
  String? pendingPayload;
  bool _loaded = false;
  bool _observing = false;
  Timer? _timer;
  AppState? _s;

  String get sig => snoozes.entries.map((e) => '${e.key}:${e.value}').join(',');

  Future<void> start(AppState s) async {
    _s = s;
    if (!_loaded) {
      try {
        final sp = await SharedPreferences.getInstance();
        final raw = sp.getString(_prefsKey);
        if (raw != null) {
          final j = jsonDecode(raw) as Map<String, dynamic>;
          handled.addAll(((j['h'] ?? []) as List).map((e) => '$e'));
          ((j['s'] ?? {}) as Map<String, dynamic>).forEach((k, v) => snoozes[k] = (v as num).toInt());
        }
      } catch (_) {}
      _loaded = true;
    }
    await applyNative();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => check());
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(_ResumeCheck(() async {
        await applyNative();
        check();
      }));
    }
    check();
    final pp = pendingPayload;
    if (pp != null) {
      pendingPayload = null;
      openFromPayload(pp);
    }
  }

  Future<void> _save() async {
    try {
      final sp = await SharedPreferences.getInstance();
      // forget old keys so the list stays small
      final h = handled.toList();
      final keep = h.length > 400 ? h.sublist(h.length - 400) : h;
      await sp.setString(_prefsKey, jsonEncode({'h': keep, 's': snoozes}));
    } catch (_) {}
  }

  static String _key(Task t) => '${t.id}|${t.due.year}-${t.due.month}-${t.due.day}|${t.timeMin}';

  /// Applies what was tapped on the floating reminder card while the app was closed.
  Future<void> applyNative() async {
    final s = _s;
    if (s == null || !_loaded) return;
    final acts = await NativeAlarm.takeActions();
    if (acts.isEmpty) return;
    for (final a in acts) {
      final p = a.split('|');
      if (p.length < 3) continue;
      final id = p[0];
      Task? task;
      for (final pr in s.allProjects) {
        for (final t in pr.tasks) {
          if (t.id == id) task = t;
        }
      }
      if (task == null) continue;
      final key = _key(task);
      if (p[1] == 'dismiss') {
        handled.add(key);
        snoozes.remove(id);
      } else if (p[1] == 'snooze') {
        snoozes[id] = int.tryParse(p[2]) ?? DateTime.now().millisecondsSinceEpoch;
        _shown.remove(key);
      }
    }
    await _save();
    Notifier.sync(s);
  }

  void check() {
    final s = _s;
    if (s == null || !_loaded || !s.notifTasks) return;
    final now = DateTime.now();
    var changed = false;
    for (final p in s.allProjects) {
      if (p.trashed || p.status == PStatus.hold) continue;
      for (final t in p.tasks) {
        if (t.done || t.timeMin == null) continue;
        final key = _key(t);
        if (handled.contains(key) || _shown.contains(key)) continue;
        final snz = snoozes[t.id];
        final fire = snz != null
            ? DateTime.fromMillisecondsSinceEpoch(snz)
            : DateTime(t.due.year, t.due.month, t.due.day, t.timeMin! ~/ 60, t.timeMin! % 60);
        if (fire.isAfter(now)) continue;
        if (snz == null && now.difference(fire).inMinutes > 180) {
          handled.add(key); // too long ago to interrupt you with it now
          changed = true;
          continue;
        }
        _shown.add(key);
        _queue.add(ReminderItem(t.id, t.name, p.id, p.name, key, fire));
        Notifier.cancelTask(t.id); // the card replaces the phone notification
      }
    }
    if (changed) _save();
    _next();
  }

  void _next() {
    if (current != null || _queue.isEmpty) return;
    current = _queue.removeAt(0);
    HapticFeedback.mediumImpact();
    notifyListeners();
  }

  /// Opened by tapping the phone notification.
  void openFromPayload(String? id) {
    final s = _s;
    if (id == null || id.isEmpty) return;
    if (s == null || !_loaded) {
      pendingPayload = id;
      return;
    }
    for (final p in s.allProjects) {
      for (final t in p.tasks) {
        if (t.id != id || t.done) continue;
        final it = ReminderItem(t.id, t.name, p.id, p.name, _key(t), DateTime.now());
        if (current != null && current!.taskId != id) _queue.insert(0, current!);
        _shown.add(it.key);
        current = it;
        notifyListeners();
        return;
      }
    }
  }

  void dismiss() {
    final c = current;
    if (c == null) return;
    handled.add(c.key);
    snoozes.remove(c.taskId);
    current = null;
    _save();
    notifyListeners();
    final s = _s;
    if (s != null) Notifier.sync(s);
    _next();
  }

  void snooze(int minutes) {
    final c = current;
    if (c == null) return;
    snoozes[c.taskId] = DateTime.now().add(Duration(minutes: minutes)).millisecondsSinceEpoch;
    _shown.remove(c.key);
    current = null;
    _save();
    notifyListeners();
    final s = _s;
    if (s != null) Notifier.sync(s); // plans a phone notification for the snooze time too
    _next();
  }

  void open() {
    final c = current;
    if (c == null) return;
    final ctx = navKey.currentContext;
    dismiss();
    if (ctx != null) Navigator.of(ctx).push(CupertinoPageRoute(builder: (_) => ProjectScreen(id: c.projectId)));
  }
}

/// The half-page card.
class _ResumeCheck with WidgetsBindingObserver {
  final VoidCallback cb;
  _ResumeCheck(this.cb);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      cb();
      Future.delayed(const Duration(seconds: 2), cb);
    }
  }
}

class ReminderOverlay extends StatefulWidget {
  const ReminderOverlay({super.key});
  @override
  State<ReminderOverlay> createState() => _ReminderOverlayState();
}

class _ReminderOverlayState extends State<ReminderOverlay> {
  final rem = Reminders.i;
  int snoozeMin = 10;

  @override
  void initState() {
    super.initState();
    rem.addListener(_on);
  }

  @override
  void dispose() {
    rem.removeListener(_on);
    super.dispose();
  }

  void _on() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final it = rem.current;
    final mq = MediaQuery.of(context);
    return IgnorePointer(
      ignoring: it == null,
      child: Stack(children: [
        // dimmed, blurred background
        AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: it == null ? 0 : 1,
          child: GestureDetector(
            onTap: () {},
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: it == null ? 0.01 : 7, sigmaY: it == null ? 0.01 : 7),
              child: Container(color: Colors.black.withOpacity(0.25)),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          left: 14,
          right: 14,
          bottom: it == null ? -(mq.size.height * 0.7) : math.max(14.0, mq.padding.bottom + 4),
          child: it == null ? const SizedBox(height: 10) : _card(it),
        ),
      ]),
    );
  }

  Widget _card(ReminderItem it) {
    final m = (it.at.hour * 60 + it.at.minute);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(40),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.18), blurRadius: 30, offset: const Offset(0, 10))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 92,
            height: 92,
            child: CustomPaint(
              painter: _BadgePainter(),
              child: const Center(child: Icon(Icons.alarm_rounded, size: 40, color: Color(0xFF0E4D2E))),
            ),
          ),
          const SizedBox(height: 14),
          Text('TASK REMINDER', style: inter(10.5, w: FontWeight.w800, color: C.muted, ls: 1.2)),
          const SizedBox(height: 8),
          Text(it.taskName, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: inter(26, w: FontWeight.w600, color: const Color(0xFF111111), ls: -0.4)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.folder_rounded, size: 16, color: C.muted),
            const SizedBox(width: 6),
            Flexible(child: Text(it.projectName, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(14, color: const Color(0xFF555555)))),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFFE5F7B8), borderRadius: BorderRadius.circular(12)),
              child: Text(fmtTime(m), style: inter(11.5, w: FontWeight.w800, color: const Color(0xFF1B3A12))),
            ),
          ]),
          const SizedBox(height: 18),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('SNOOZE FOR', style: inter(9.5, w: FontWeight.w800, color: C.muted)),
            const SizedBox(width: 10),
            for (final v in const [5, 10, 30, 60])
              GestureDetector(
                onTap: () => setState(() => snoozeMin = v),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(color: snoozeMin == v ? const Color(0xFF2B2B2B) : const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(12)),
                  child: Text(v == 60 ? '1 H' : '$v M', style: inter(10.5, w: FontWeight.w800, color: snoozeMin == v ? Colors.white : const Color(0xFF444444))),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: GestureDetector(
                onTap: () => rem.snooze(snoozeMin),
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFFE5F7B8), borderRadius: BorderRadius.circular(16)),
                  child: Text('SNOOZE', style: inter(13, w: FontWeight.w800, color: const Color(0xFF1B3A12))),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: rem.dismiss,
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFF2B2B2B), borderRadius: BorderRadius.circular(16)),
                  child: Text('DISMISS', style: inter(13, w: FontWeight.w800, color: Colors.white)),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: rem.open,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
              child: Text('OPEN PROJECT', style: inter(10.5, w: FontWeight.w800, color: C.muted)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The scalloped badge of the reminder card.
class _BadgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 3;
    final path = Path();
    const n = 360;
    for (int i = 0; i <= n; i++) {
      final a = i / n * 2 * math.pi;
      final rr = r * (1 + 0.055 * math.cos(a * 10)) - 3;
      final p = Offset(c.dx + math.cos(a) * rr, c.dy + math.sin(a) * rr);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFCDF58F));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFFA9E25E));
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}
