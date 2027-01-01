import 'package:flutter_tts/flutter_tts.dart';
import 'models.dart';
import 'theme.dart' show kLang, money, kCurrency;

/// A short, useful hint about something that needs attention.
class Nudge {
  final String en, ar;
  final String? projectId;
  const Nudge(this.en, this.ar, {this.projectId});
  String get text => kLang == 'ar' ? ar : en;
}

class Nudges {
  static List<Nudge> compute(AppState s) {
    final out = <Nudge>[];
    final today = s.today;
    final mine = s.allInvoices.where((i) => i.spaceId == s.currentSpace);
    final late = mine.where((i) => i.overdueOn(today)).toList();
    if (late.isNotEmpty) {
      final byCur = <String, double>{};
      for (final i in late) {
        byCur[i.cur] = (byCur[i.cur] ?? 0) + i.balance;
      }
      final sum = byCur.entries.map((e) => '${money(e.value)} ${e.key}').join(' + ');
      out.add(Nudge('${late.length} overdue ${late.length == 1 ? 'invoice' : 'invoices'}: $sum. Send a reminder.', '${late.length} ${late.length == 1 ? 'فاتورة متأخرة' : 'فواتير متأخرة'}: $sum. ابعت تذكير للعميل.'));
    }
    for (final p in s.projects) {
      if (p.status != PStatus.active) continue;
      final open = p.tasks.where((t) => !t.done).toList();
      final unbilled = p.tasks.where((t) => t.done && !t.invoiced && t.price > 0).toList();
      if (unbilled.isNotEmpty && !p.retOn) {
        out.add(Nudge('"${p.name}" has ${unbilled.length} finished ${unbilled.length == 1 ? 'task' : 'tasks'} not invoiced yet.', 'مشروع "${p.name}" فيه ${unbilled.length} مهام خلصت ومتفوترتش.', projectId: p.id));
      }
      final days = p.due.difference(today).inDays;
      if (open.isNotEmpty && days >= 0 && days <= 2) {
        out.add(Nudge('"${p.name}" is due ${days == 0 ? 'today' : (days == 1 ? 'tomorrow' : 'in 2 days')} with ${open.length} open ${open.length == 1 ? 'task' : 'tasks'}.', 'مشروع "${p.name}" ميعاده ${days == 0 ? 'النهاردة' : (days == 1 ? 'بكرة' : 'بعد يومين')} وفاضل ${open.length} مهام.', projectId: p.id));
      }
      if (p.revAllowed > 0 && p.revUsed > p.revAllowed) {
        out.add(Nudge('"${p.name}" passed its included revisions (${p.revUsed}/${p.revAllowed}). Time to bill extra rounds.', 'مشروع "${p.name}" عدّى التعديلات المشمولة (${p.revUsed}/${p.revAllowed}). احسب الجولات الزيادة.', projectId: p.id));
      }
      for (final t in p.tasks) {
        if (t.running && t.elapsedMs > 3 * 3600 * 1000) {
          out.add(Nudge('The timer on "${t.name}" has been running for over 3 hours. Did you forget it?', 'التايمر على "${t.name}" شغال بقاله أكتر من ٣ ساعات. نسيته؟', projectId: p.id));
        }
      }
    }
    final due = s.projects.expand((p) => p.tasks).where((t) => !t.done && !t.due.isAfter(today)).length;
    if (due > 0) out.add(Nudge('$due ${due == 1 ? 'task is' : 'tasks are'} due today or late.', '$due ${due == 1 ? 'مهمة' : 'مهام'} ميعادها النهاردة أو متأخرة.'));
    return out;
  }
}

/// Reads the day out loud (Arabic or English, whichever the app uses).
class Briefing {
  static final FlutterTts _tts = FlutterTts();

  static String text(AppState s) {
    final ar = kLang == 'ar';
    final today = s.today;
    final first = s.profile.name.trim().split(RegExp(r'\s+')).first;
    final todayTasks = <String>[];
    for (final p in s.projects) {
      if (p.status == PStatus.hold) continue;
      for (final t in p.tasks) {
        if (!t.done && !t.due.isAfter(today)) todayTasks.add(t.name);
      }
    }
    final late = s.allInvoices.where((i) => i.spaceId == s.currentSpace && i.overdueOn(today)).toList();
    final b = StringBuffer();
    final h = DateTime.now().hour;
    b.write(ar ? '${h < 12 ? 'صباح الخير' : (h < 18 ? 'أهلاً' : 'مساء الخير')} $first. ' : '${h < 12 ? 'Good morning' : (h < 18 ? 'Hello' : 'Good evening')} $first. ');
    if (todayTasks.isEmpty) {
      b.write(ar ? 'مفيش مهام مستعجلة النهاردة. ' : 'You have nothing urgent today. ');
    } else {
      final shown = todayTasks.take(4).join(ar ? '، ' : ', ');
      b.write(ar ? 'عندك ${todayTasks.length} مهام النهاردة: $shown. ' : 'You have ${todayTasks.length} ${todayTasks.length == 1 ? 'task' : 'tasks'} today: $shown. ');
    }
    if (late.isNotEmpty) {
      final total = late.fold<double>(0, (a, i) => a + i.balance);
      b.write(ar ? 'وفيه ${late.length} فواتير متأخرة بحوالي ${money(total)} ${late.first.cur}. ' : 'There ${late.length == 1 ? 'is' : 'are'} ${late.length} overdue ${late.length == 1 ? 'invoice' : 'invoices'}, about ${money(total)} ${late.first.cur}. ');
    }
    final nudges = Nudges.compute(s).where((n) => n.projectId != null).take(2);
    for (final n in nudges) {
      b.write('${n.text} ');
    }
    b.write(ar ? 'يوم موفق!' : 'Have a great day!');
    return b.toString();
  }

  static Future<void> speak(AppState s, {String? custom}) async {
    final ar = kLang == 'ar';
    try {
      await _tts.stop();
      await _tts.setLanguage(ar ? 'ar-EG' : 'en-US');
      await _tts.setSpeechRate(0.46);
      await _tts.speak(custom ?? text(s));
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
