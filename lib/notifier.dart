import 'dart:async';
import 'package:flutter/material.dart' show Color;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'models.dart';
import 'theme.dart' show kLang, fmtTime, money;
import 'l10n.dart' show arCount, tr;
import 'reminders.dart';
import 'native_alarm.dart';

/// Local (on-device) reminders: no server needed.
/// Everything is re-scheduled whenever the data changes, so the texts stay current.
class Notifier {
  static final FlutterLocalNotificationsPlugin _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _busy = false;
  static bool _again = false;
  static String lastError = '';
  static String initError = '';

  static Future<void> init() async {
    if (kIsWeb) return; // reminders are phone-only
    try {
      tzdata.initializeTimeZones();
      await _p.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('ic_stat_sabaar')),
        onDidReceiveNotificationResponse: (r) => Reminders.i.openFromPayload(r.payload),
      );
      _ready = true;
      try {
        final d = await _p.getNotificationAppLaunchDetails();
        if (d?.didNotificationLaunchApp == true) Reminders.i.pendingPayload = d?.notificationResponse?.payload;
      } catch (_) {}
    } catch (e) {
      initError = '$e';
    }
  }

  static Future<bool> requestPermission() async {
    if (kIsWeb || !_ready) return false;
    try {
      final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final ok = await a?.requestNotificationsPermission();
      try {
        await a?.requestExactAlarmsPermission();
      } catch (_) {}
      try {
        // Android 14+: lets reminders open full screen over the lock screen
        await (a as dynamic)?.requestFullScreenIntentPermission();
      } catch (_) {}
      return ok ?? true;
    } catch (_) {
      return false;
    }
  }

  /// The phone's own clock (including daylight saving) decides the local time;
  /// the notification is scheduled at that exact moment.
  static tz.TZDateTime _z(int y, int mo, int d, int h, int mi) => tz.TZDateTime.from(DateTime(y, mo, d, h, mi), tz.UTC);

  /// keeps a task name's own direction inside a line of another direction
  static String _iso(String s) => '\u2068$s\u2069';
  static String _h(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
  static String _b(String s) => '<b>${_h(s)}</b>';

  /// a list line: a bullet on the reading side, the name isolated so mixed Arabic and English never scramble
  static String _li(bool ar, String name, [String extra = '']) => '${ar ? '\u200F' : '\u200E'}•  ${_h(_iso(name))}${extra.isEmpty ? '' : '  ·  ${_h(_iso(extra))}'}';

  static StyleInformation _style(String title, String body, List<String>? lines, String? summary) {
    if (lines == null || lines.isEmpty) return BigTextStyleInformation(body);
    return InboxStyleInformation(lines, htmlFormatLines: true, contentTitle: title, summaryText: summary);
  }

  static int _taskId(String id) => 100000 + (id.hashCode & 0x7FFFF);

  static bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static Future<void> cancelTask(String taskId) async {
    if (!_ready) return;
    try {
      await _p.cancel(_taskId(taskId));
    } catch (_) {}
  }

  static Future<void> _at(int id, tz.TZDateTime when, String title, String body, String channel, String channelName, {String? payload, List<String>? lines, String? summary}) async {
    if (when.isBefore(tz.TZDateTime.now(tz.UTC).add(const Duration(seconds: 5)))) return;
    final alarm = channel == 'task_alarm';
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        channelName,
        importance: alarm ? Importance.max : Importance.high,
        priority: alarm ? Priority.max : Priority.high,
        fullScreenIntent: alarm,
        category: alarm ? AndroidNotificationCategory.alarm : null,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: alarm ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
        enableVibration: true,
        autoCancel: true,
        icon: 'ic_stat_sabaar',
        largeIcon: const DrawableResourceAndroidBitmap('notif_large'),
        color: const Color(0xFF1F2E4D),
        styleInformation: _style(title, body, lines, summary),
      ),
    );
    for (final mode in [AndroidScheduleMode.exactAllowWhileIdle, AndroidScheduleMode.inexactAllowWhileIdle]) {
      try {
        await _p.zonedSchedule(
          id,
          title,
          body,
          when,
          details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          payload: payload,
        );
        return;
      } catch (e) {
        lastError = '$e';
      }
    }
  }

  /// Shows one notification now and schedules one in a minute; returns a short report.
  static Future<String> test() async {
    if (kIsWeb) return 'Notifications are only available in the Android app.';
    if (!_ready) return 'Notifications could not start. $initError';
    final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final out = <String>[];
    try {
      out.add('Allowed: ${await a?.areNotificationsEnabled()}');
      out.add('Exact alarms: ${await a?.canScheduleExactNotifications()}');
    } catch (e) {
      out.add('Status error: $e');
    }
    const details = NotificationDetails(
      android: AndroidNotificationDetails('test', 'Test', importance: Importance.high, priority: Priority.high),
    );
    try {
      await _p.show(9001, 'Sabaar', 'Test notification: it works', details);
      out.add('Instant: sent');
    } catch (e) {
      out.add('Instant error: $e');
    }
    lastError = '';
    final when = tz.TZDateTime.now(tz.UTC).add(const Duration(minutes: 1));
    await _at(9002, when, 'Sabaar', 'Scheduled test: it works', 'test', 'Test');
    out.add(lastError.isEmpty ? 'Scheduled for 1 minute from now' : 'Schedule error: $lastError');
    try {
      out.add('Pending: ${(await _p.pendingNotificationRequests()).length}');
    } catch (_) {}
    return out.join('\n');
  }

  static String _liveSig = '';

  /// A pinned notification with a live counter for the running timer (the counter runs on the phone itself,
  /// so it keeps counting with the app closed). Removed when the timer stops.
  static Future<void> liveTimer(AppState s, {bool force = false}) async {
    if (!_ready) return;
    try {
      final r = s.runningTimer;
      final sig = r == null ? '' : '${r.t.id}|${r.t.timerStart?.millisecondsSinceEpoch}|${r.t.name}|${r.p.name}|$kLang';
      if (!force && sig == _liveSig) return;
      _liveSig = sig;
      if (r == null) {
        await _p.cancel(7000);
        return;
      }
      final ar = kLang == 'ar';
      final started = DateTime.now().millisecondsSinceEpoch - r.t.elapsedMs;
      await _p.show(
        7000,
        r.t.name,
        ar ? 'المؤقت يعمل  ·  ${r.p.name}' : 'Timer running  ·  ${r.p.name}',
        NotificationDetails(
          android: AndroidNotificationDetails(
            'timer_live',
            ar ? 'المؤقت الجاري' : 'Running timer',
            channelDescription: ar ? 'عدّاد مثبّت أثناء عمل المؤقت' : 'A pinned counter while a timer is running',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            playSound: false,
            enableVibration: false,
            showWhen: true,
            usesChronometer: true,
            when: started,
            category: AndroidNotificationCategory.status,
            visibility: NotificationVisibility.public,
            icon: 'ic_stat_sabaar',
            largeIcon: const DrawableResourceAndroidBitmap('notif_large'),
            color: const Color(0xFF3D63FF),
            colorized: false,
            subText: ar ? 'صبار' : 'Sabaar',
          ),
        ),
      );
    } catch (e) {
      lastError = '$e';
    }
  }

  static Timer? _debounce;
  static String _lastSig = '';

  /// Re-plans the reminders a few seconds after the last change, and only when
  /// something that affects them changed - so taps and scrolling are never slowed down.
  static void sync(AppState s) {
    if (!_ready) return;
    liveTimer(s); // instant, no waiting
    final sig = StringBuffer('${Reminders.i.sig}|${DateTime.now().day}|${kLang}|${s.notifMorning}${s.notifMorningMin}|${s.notifEvening}${s.notifEveningMin}|${s.notifTasks}${s.notifInvoices}${s.notifLate}|');
    for (final p in s.allProjects) {
      if (p.trashed) continue;
      for (final t in p.tasks) {
        sig.write('${t.id},${t.name},${p.name},${t.done},${t.due.millisecondsSinceEpoch},${t.timeMin},${t.doneAt?.day},${t.timerStart?.millisecondsSinceEpoch};');
      }
    }
    for (final i in s.allInvoices) {
      if (i.quote) continue;
      sig.write('${i.id},${i.due.millisecondsSinceEpoch},${i.paid},${i.balance.round()};');
    }
    final now = sig.toString();
    if (now == _lastSig) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 4), () {
      _lastSig = now;
      _syncNow(s);
    });
  }

  static Future<void> _syncNow(AppState s) async {
    if (!_ready) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await _run(s);
      } while (_again);
    } catch (_) {}
    _busy = false;
  }

  static Future<void> _native(int id, DateTime at, Task t, String project) => NativeAlarm.schedule(id, at, t.id,
      name: t.name,
      project: project,
      timeLabel: fmtTime(at.hour * 60 + at.minute),
      ar: kLang == 'ar',
      labels: [tr('TASK REMINDER'), tr('SNOOZE FOR'), tr('SNOOZE'), tr('DISMISS'), tr('OPEN SABAAR')],
      chips: [tr('5 M'), tr('10 M'), tr('30 M'), tr('1 H')]);

  static Future<void> _run(AppState s) async {
    await _p.cancelAll();
    await NativeAlarm.clear();
    final ar = kLang == 'ar';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final all = <({Project p, Task t})>[];
    for (final p in s.allProjects) {
      if (p.trashed) continue;
      for (final t in p.tasks) {
        all.add((p: p, t: t));
      }
    }

    // the running timer lives in one pinned notification with its own live counter
    await liveTimer(s, force: true);

    // reminders set on single tasks
    if (s.notifTasks) {
      var n = 0;
      for (final e in all) {
        if (e.t.done || e.t.timeMin == null || n >= 300) continue;
        final m = e.t.timeMin!;
        final d = e.t.due;
        await _at(_taskId(e.t.id), _z(d.year, d.month, d.day, m ~/ 60, m % 60), e.t.name, e.p.name, 'task_alarm',
            ar ? 'تذكير المهام' : 'Task reminders', payload: e.t.id);
        n++;
        final dueAt = DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
        if (dueAt.isAfter(DateTime.now())) await _native(_taskId(e.t.id), dueAt, e.t, e.p.name);
      }
      // snoozed reminders ring again at the time chosen
      var k = 0;
      for (final e in all) {
        final until = Reminders.i.snoozes[e.t.id];
        if (until == null || e.t.done || k >= 40) continue;
        final at = DateTime.fromMillisecondsSinceEpoch(until);
        await _at(6000 + k, _z(at.year, at.month, at.day, at.hour, at.minute), e.t.name, e.p.name, 'task_alarm',
            ar ? 'تذكير المهام' : 'Task reminders', payload: e.t.id);
        if (at.isAfter(DateTime.now())) await _native(6000 + k, at, e.t, e.p.name);
        k++;
      }
    }

    final late = all.where((e) => !e.t.done && e.t.due.isBefore(today)).length;
    for (int k = 0; k < 14; k++) {
      final day = DateTime(today.year, today.month, today.day + k);

      if (s.notifLate || s.notifInvoices) await _lateDigest(s, all, day, k, ar);

      if (s.notifMorning) {
        final due = all.where((e) => !e.t.done && _same(e.t.due, day)).toList();
        if (due.isNotEmpty || (late > 0 && !s.notifLate)) {
          final lines = <String>[
            for (final e in due.take(6)) _li(ar, e.t.name, e.t.timeMin == null ? '' : fmtTime(e.t.timeMin!)),
          ];
          if (due.length > 6) lines.add(ar ? '+ ${due.length - 6} أخرى' : '+ ${due.length - 6} more');
          if (late > 0 && !s.notifLate) lines.add(_b(ar ? 'متأخرة: $late' : 'Overdue: $late'));
          final title = due.isEmpty
              ? (ar ? 'مهام متأخرة' : 'Overdue tasks')
              : (ar ? 'مهام اليوم (${due.length})' : 'Today: ${due.length} ${due.length == 1 ? 'task' : 'tasks'}');
          final first = due.isEmpty ? '' : due.take(2).map((e) => _iso(e.t.name)).join('  ·  ');
          final m = s.notifMorningMin;
          await _at(1000 + k, _z(day.year, day.month, day.day, m ~/ 60, m % 60), title, first.isEmpty ? lines.join('\n') : first, 'daily_summary',
              ar ? 'الملخص اليومي' : 'Daily summary',
              lines: lines, summary: ar ? 'صبار' : 'Sabaar');
        }
      }

      if (s.notifEvening) {
        String title = ar ? 'ملخص اليوم' : "Today's summary";
        String body;
        List<String>? eveLines;
        if (k == 0) {
          final done = all.where((e) => e.t.done && e.t.doneAt != null && _same(e.t.doneAt!, today)).toList();
          final left = all.where((e) => !e.t.done && !e.t.due.isAfter(today)).length;
          if (done.isEmpty && left == 0) {
            body = ar ? 'لا توجد مهام مجدولة اليوم. مساءً سعيداً!' : 'Nothing planned today. Enjoy your evening!';
          } else {
            eveLines = <String>[
              _b(ar ? 'المنجز: ${done.length}' : 'Done: ${done.length}'),
              for (final e in done.take(4)) '${ar ? '\u200F' : '\u200E'}✓  ${_h(_iso(e.t.name))}',
              if (done.length > 4) (ar ? '+ ${done.length - 4} أخرى' : '+ ${done.length - 4} more'),
              _b(ar ? 'المتبقي: $left' : 'Left: $left'),
            ];
            body = ar ? 'المنجز ${done.length}  ·  المتبقي $left' : 'Done ${done.length}  ·  Left $left';
          }
        } else {
          body = ar ? 'افتح صبار لمراجعة ما أنجزته اليوم.' : 'Open Sabaar to review what you got done today.';
        }
        final m = s.notifEveningMin;
        await _at(2000 + k, _z(day.year, day.month, day.day, m ~/ 60, m % 60), title, body, 'daily_summary',
            ar ? 'الملخص اليومي' : 'Daily summary',
            lines: eveLines, summary: ar ? 'صبار' : 'Sabaar');
      }
    }
  }

  /// One notification each morning while tasks or invoices are past their due date.
  static Future<void> _lateDigest(AppState s, List<({Project p, Task t})> all, DateTime day, int k, bool ar) async {
    final tasks = s.notifLate ? all.where((e) => !e.t.done && e.t.due.isBefore(day)).toList() : <({Project p, Task t})>[];
    final invs = <Invoice>[];
    if (s.notifInvoices) {
      for (final inv in s.allInvoices) {
        final pr = s.project(inv.projectId);
        if (pr == null || pr.trashed) continue;
        if (inv.overdueOn(day)) invs.add(inv);
      }
    }
    if (tasks.isEmpty && invs.isEmpty) return;
    int ago(DateTime d) => day.difference(DateTime(d.year, d.month, d.day)).inDays;
    String when(int n) => ar ? 'منذ ${arCount(n, 'يوم', 'يومين', 'أيام', 'يوماً')}' : (n == 1 ? '1 day late' : '$n days late');
    final lines = <String>[];
    if (tasks.isNotEmpty) {
      lines.add(_b(ar ? 'مهام متأخرة  ·  ${tasks.length}' : 'Late tasks  ·  ${tasks.length}'));
      for (final e in tasks.take(4)) {
        lines.add(_li(ar, e.t.name, when(ago(e.t.due))));
      }
      if (tasks.length > 4) lines.add(ar ? '+ ${tasks.length - 4} أخرى' : '+ ${tasks.length - 4} more');
    }
    if (invs.isNotEmpty) {
      lines.add(_b(ar ? 'فواتير متأخرة  ·  ${invs.length}' : 'Overdue invoices  ·  ${invs.length}'));
      for (final inv in invs.take(3)) {
        final pr = s.project(inv.projectId);
        lines.add(_li(ar, '${inv.code}  ${pr?.name ?? ''}', '${money(inv.balance)} ${inv.cur}'));
      }
      if (invs.length > 3) lines.add(ar ? '+ ${invs.length - 3} أخرى' : '+ ${invs.length - 3} more');
    }
    final parts = <String>[
      if (tasks.isNotEmpty) (ar ? arCount(tasks.length, 'مهمة متأخرة واحدة', 'مهمتان متأخرتان', 'مهام متأخرة', 'مهمة متأخرة') : '${tasks.length} late ${tasks.length == 1 ? 'task' : 'tasks'}'),
      if (invs.isNotEmpty) (ar ? arCount(invs.length, 'فاتورة متأخرة واحدة', 'فاتورتان متأخرتان', 'فواتير متأخرة', 'فاتورة متأخرة') : '${invs.length} overdue ${invs.length == 1 ? 'invoice' : 'invoices'}'),
    ];
    final title = parts.join('  ·  ');
    final body = tasks.isNotEmpty ? _iso(tasks.first.t.name) : _iso(invs.first.code);
    final m = s.notifMorningMin;
    final at = DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
    final chName = ar ? 'المتأخرات' : 'Late items';
    if (k == 0 && !at.isAfter(DateTime.now())) {
      // today's time has passed: tell them now, once per day
      try {
        final sp = await SharedPreferences.getInstance();
        final key = '${day.year}-${day.month}-${day.day}';
        if (sp.getString('sabaar_late_shown') != key) {
          await sp.setString('sabaar_late_shown', key);
          await _p.show(
            4000,
            title,
            body,
            NotificationDetails(
              android: AndroidNotificationDetails('late_items', chName,
                  importance: Importance.high,
                  priority: Priority.high,
                  icon: 'ic_stat_sabaar',
        largeIcon: const DrawableResourceAndroidBitmap('notif_large'),
                  color: const Color(0xFF1F2E4D),
                  styleInformation: _style(title, body, lines, ar ? 'صبار' : 'Sabaar')),
            ),
          );
        }
      } catch (e) {
        lastError = '$e';
      }
      return;
    }
    await _at(4000 + k, _z(day.year, day.month, day.day, m ~/ 60, m % 60), title, body, 'late_items', chName, lines: lines, summary: ar ? 'صبار' : 'Sabaar');
  }
}
