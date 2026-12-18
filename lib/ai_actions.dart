import 'dart:convert';
import 'models.dart';
import 'doc_engine.dart';
import 'extras.dart';
import 'messages.dart';
import 'nudges.dart';
import 'theme.dart' show kCurrencies, kCurrency, kLang, money, dPill;

/// One thing the assistant wants to do in the app.
class AiAction {
  final String type;
  final Map<String, dynamic> a;
  String badge = '';
  String title = '';
  List<String> lines = [];
  bool danger = false;
  bool skip = false; // could not be matched to anything in the app
  String? warn;
  AiAction(this.type, this.a);
}

class AiCommand {
  String reply;
  List<AiAction> actions;
  String? openProjectId;
  Map<String, String>? draft; // a message to show after applying: title, text, phone, email, subject
  String? speak; // text to read out loud
  AiCommand(this.reply, this.actions);
}

String _t(String en, String ar) => kLang == 'ar' ? ar : en;

/// Turns the assistant's JSON answer into actions, shows them for review, and carries them out.
class AiActions {
  // ------------------------------------------------------------ text matching
  static String norm(String s) {
    var x = s.toLowerCase().trim();
    x = x.replaceAll(RegExp('[ً-ٰٟـ]'), '');
    x = x.replaceAll(RegExp('[أإآ]'), 'ا').replaceAll('ى', 'ي').replaceAll('ة', 'ه').replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');
    const ar = '٠١٢٣٤٥٦٧٨٩';
    for (int i = 0; i < 10; i++) {
      x = x.replaceAll(ar[i], '$i');
    }
    x = x.replaceAll(RegExp(r'[^\p{L}\p{N}# ]', unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return x;
  }

  static double _score(String q, String name) {
    final a = norm(q), b = norm(name);
    if (a.isEmpty || b.isEmpty) return 0;
    if (a == b) return 100;
    if (b.contains(a)) return 70 + 25 * a.length / b.length;
    if (a.contains(b)) return 65 + 25 * b.length / a.length;
    final ta = a.split(' ').toSet(), tb = b.split(' ').toSet();
    final common = ta.intersection(tb).length;
    if (common == 0) return 0;
    return 60.0 * common / (ta.length > tb.length ? ta.length : tb.length);
  }

  static T? _best<T>(Iterable<T> items, String q, String Function(T) name, {double min = 40}) {
    T? best;
    var bs = 0.0;
    for (final i in items) {
      final sc = _score(q, name(i));
      if (sc > bs) {
        bs = sc;
        best = i;
      }
    }
    return bs >= min ? best : null;
  }

  static Project? project(AppState s, dynamic q) {
    final t = '${q ?? ''}'.trim();
    if (t.isEmpty) return null;
    final byName = _best<Project>(s.projects, t, (p) => p.name);
    if (byName != null) return byName;
    return _best<Project>(s.projects, t, (p) => p.client);
  }

  static Task? task(AppState s, Project? p, dynamic q) {
    final t = '${q ?? ''}'.trim();
    if (t.isEmpty) return null;
    if (p != null) return _best<Task>(p.tasks, t, (x) => x.name);
    return null;
  }

  /// Invoice by its number ("#0012", "12", "Q-0003") or, failing that, the latest one of a project.
  static Invoice? invoice(AppState s, dynamic q, {Project? p}) {
    final t = '${q ?? ''}'.trim();
    final mine = s.allInvoices.where((i) => i.spaceId == s.currentSpace).toList();
    final digits = RegExp(r'\d+').firstMatch(norm(t))?.group(0);
    if (digits != null) {
      final n = int.tryParse(digits);
      final wantQuote = RegExp(r'(^|[^a-z])q[- ]?\d|quote|عرض').hasMatch(norm(t));
      final hit = mine.where((i) => i.number == n && i.quote == wantQuote).toList();
      if (hit.isNotEmpty) return hit.first;
      final any = mine.where((i) => i.number == n).toList();
      if (any.isNotEmpty) return any.first;
    }
    Project? pr = p;
    if (pr == null && t.isNotEmpty) pr = project(s, t);
    if (pr != null) {
      final list = mine.where((i) => i.projectId == pr!.id).toList();
      if (list.isEmpty) return null;
      final unpaid = list.where((i) => !i.quote && !i.paid).toList();
      final pool = unpaid.isNotEmpty ? unpaid : list;
      pool.sort((a, b) => b.number.compareTo(a.number));
      return pool.first;
    }
    return null;
  }

  static Client? client(AppState s, dynamic q) {
    final t = '${q ?? ''}'.trim();
    if (t.isEmpty) return null;
    return _best<Client>(s.clients, t, (c) => c.name);
  }

  /// A proposal or contract: by project and kind, or the newest one.
  static DocItem? doc(AppState s, Map<String, dynamic> a) {
    final p = project(s, a['project']);
    final k = '${a['kind'] ?? ''}';
    var list = s.allDocs.where((d) => (p == null || d.projectId == p.id) && (k.isEmpty || d.kind == k)).toList();
    if (list.isEmpty && '${a['doc'] ?? ''}'.isNotEmpty) {
      final hit = _best<DocItem>(s.allDocs, '${a['doc']}', (d) => d.title, min: 30);
      return hit;
    }
    if (list.isEmpty) return null;
    list.sort((x, y) => y.at.compareTo(x.at));
    return list.first;
  }

  // ------------------------------------------------------------ value helpers
  static double? _num(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(norm('$v').replaceAll(',', ''));
  }

  static DateTime? _date(dynamic v) {
    if (v is! String) return null;
    final d = DateTime.tryParse(v);
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  static String? _cur(dynamic v) {
    final c = '${v ?? ''}'.toUpperCase().trim();
    return kCurrencies.contains(c) ? c : null;
  }

  static Prio? _prio(dynamic v) {
    final p = '${v ?? ''}'.toLowerCase();
    if (p == 'high' || p == 'urgent') return Prio.urgent;
    if (p == 'low') return Prio.low;
    if (p == 'medium' || p == 'normal') return Prio.normal;
    return null;
  }

  static int? _time(dynamic v) {
    if (v is! String) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(v.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!), mi = int.parse(m.group(2)!);
    if (h > 23 || mi > 59) return null;
    return h * 60 + mi;
  }

  static List<Map<String, dynamic>> _list(dynamic v) => v is List ? [for (final e in v) if (e is Map) e.cast<String, dynamic>()] : const [];

  static String _taskLine(Map<String, dynamic> t) {
    final b = StringBuffer(('${t['name'] ?? ''}').trim());
    final d = _date(t['due']);
    if (d != null) b.write('  ·  ${dPill(d)}');
    final pr = _num(t['price']);
    if (pr != null && pr > 0) b.write('  ·  ${money(pr)} ${_cur(t['currency']) ?? kCurrency}');
    final tm = _time(t['time']);
    if (tm != null) b.write('  ·  ${(tm ~/ 60).toString().padLeft(2, '0')}:${(tm % 60).toString().padLeft(2, '0')}');
    return b.toString();
  }

  // ------------------------------------------------------------ parsing
  static AiCommand parse(String content, AppState s) {
    final x = content.indexOf('{');
    final y = content.lastIndexOf('}');
    if (x < 0 || y <= x) throw FormatException(_t('I could not understand that. Try saying it again.', 'لم أفهم ذلك. حاول مرة أخرى.'));
    final j = jsonDecode(content.substring(x, y + 1)) as Map<String, dynamic>;
    final acts = <AiAction>[];
    for (final e in _list(j['actions'])) {
      final type = '${e['type'] ?? ''}'.trim();
      if (type.isEmpty) continue;
      acts.add(AiAction(type, e));
    }
    final cmd = AiCommand('${j['reply'] ?? ''}'.trim(), acts);
    final created = <String>{}; // projects created earlier in the same plan
    for (final a in acts) {
      _prepare(a, s, created);
    }
    return cmd;
  }

  static void _prepare(AiAction act, AppState s, Set<String> created) {
    final a = act.a;
    Project? proj() {
      final p = project(s, a['project']);
      if (p == null && created.contains(norm('${a['project'] ?? ''}'))) return Project(id: '_', spaceId: '', name: '${a['project']}', due: s.today);
      return p;
    }

    String missing(String what, dynamic q) => _t('Could not find $what "${q ?? ''}"', 'لم أجد $what "${q ?? ''}"');

    switch (act.type) {
      case 'create_project':
        {
          final name = '${a['name'] ?? ''}'.trim();
          created.add(norm(name));
          act
            ..badge = _t('NEW PROJECT', 'مشروع جديد')
            ..title = name.isEmpty ? _t('New project', 'مشروع جديد') : name;
          final cl = '${a['client'] ?? ''}'.trim();
          if (cl.isNotEmpty) act.lines.add(_t('Client: $cl', 'العميل: $cl'));
          final ret = a['retainer'];
          if (ret is Map && _num(ret['amount']) != null) act.lines.add(_t('Monthly retainer: ${money(_num(ret['amount'])!)} ${_cur(ret['currency']) ?? kCurrency}', 'اتفاق شهري: ${money(_num(ret['amount'])!)} ${_cur(ret['currency']) ?? kCurrency}'));
          final hr = a['hourly'];
          if (hr is Map && _num(hr['rate']) != null) act.lines.add(_t('Hourly rate: ${money(_num(hr['rate'])!)} ${_cur(hr['currency']) ?? kCurrency}', 'سعر الساعة: ${money(_num(hr['rate'])!)} ${_cur(hr['currency']) ?? kCurrency}'));
          for (final t in _list(a['tasks'])) {
            act.lines.add('• ${_taskLine(t)}');
          }
          break;
        }
      case 'add_tasks':
        {
          final p = proj();
          act
            ..badge = _t('ADD TASKS', 'إضافة مهام')
            ..title = '${a['project'] ?? ''}';
          if (p == null) {
            act.badge = _t('NEW PROJECT', 'مشروع جديد');
            act.warn = _t('No project with this name yet, so a new one is created.', 'لا يوجد مشروع بهذا الاسم، سيتم إنشاء مشروع جديد.');
            created.add(norm('${a['project'] ?? ''}'));
          } else {
            act.title = p.name;
          }
          for (final t in _list(a['tasks'])) {
            act.lines.add('• ${_taskLine(t)}');
          }
          break;
        }
      case 'update_task':
      case 'delete_task':
      case 'start_timer':
      case 'finish_timer':
        {
          final p = proj();
          final t = task(s, p, a['task']);
          act.badge = switch (act.type) {
            'update_task' => _t('EDIT TASK', 'تعديل مهمة'),
            'delete_task' => _t('DELETE TASK', 'حذف مهمة'),
            'start_timer' => _t('START TIMER', 'تشغيل المؤقت'),
            _ => _t('FINISH TIMER', 'إنهاء المؤقت'),
          };
          act.danger = act.type == 'delete_task';
          if (p == null) {
            act.skip = true;
            act.title = '${a['task'] ?? ''}';
            act.warn = missing(_t('project', 'المشروع'), a['project']);
          } else if (t == null) {
            act.skip = true;
            act.title = '${a['task'] ?? ''}';
            act.warn = missing(_t('task', 'المهمة'), a['task']);
          } else {
            act.title = '${t.name}  ·  ${p.name}';
            if (act.type == 'update_task') {
              if (a['name'] != null) act.lines.add(_t('Name: ${a['name']}', 'الاسم: ${a['name']}'));
              final d = _date(a['due']);
              if (d != null) act.lines.add(_t('Due: ${dPill(d)}', 'الموعد: ${dPill(d)}'));
              final pr = _num(a['price']);
              if (pr != null) act.lines.add(_t('Price: ${money(pr)} ${_cur(a['currency']) ?? t.cur}', 'السعر: ${money(pr)} ${_cur(a['currency']) ?? t.cur}'));
              final pri = _prio(a['priority']);
              if (pri != null) act.lines.add(_t('Priority: ${a['priority']}', 'الأولوية: ${a['priority']}'));
              final tm = _time(a['time']);
              if (tm != null) act.lines.add(_t('Reminder at ${a['time']}', 'تذكير الساعة ${a['time']}'));
              if (a['done'] is bool) act.lines.add((a['done'] as bool) ? _t('Mark as done', 'تحديد كمنجزة') : _t('Mark as not done', 'تحديد كغير منجزة'));
            }
          }
          break;
        }
      case 'update_project':
      case 'delete_project':
        {
          final p = proj();
          act.badge = act.type == 'delete_project' ? _t('DELETE PROJECT', 'حذف مشروع') : _t('EDIT PROJECT', 'تعديل مشروع');
          act.danger = act.type == 'delete_project';
          if (p == null) {
            act.skip = true;
            act.title = '${a['project'] ?? ''}';
            act.warn = missing(_t('project', 'المشروع'), a['project']);
          } else {
            act.title = p.name;
            if (act.type == 'delete_project') {
              act.lines.add(_t('Moves it to the trash (kept for a while).', 'سينتقل إلى سلة المحذوفات.'));
            } else {
              if (a['name'] != null) act.lines.add(_t('Name: ${a['name']}', 'الاسم: ${a['name']}'));
              if (a['client'] != null) act.lines.add(_t('Client: ${a['client']}', 'العميل: ${a['client']}'));
              final d = _date(a['due']);
              if (d != null) act.lines.add(_t('Due: ${dPill(d)}', 'الموعد: ${dPill(d)}'));
              final ret = a['retainer'];
              if (ret is Map) act.lines.add(_t('Monthly retainer: ${ret['amount'] ?? ''}', 'اتفاق شهري: ${ret['amount'] ?? ''}'));
              final hr = a['hourly'];
              if (hr is Map) act.lines.add(_t('Hourly rate: ${hr['rate'] ?? ''}', 'سعر الساعة: ${hr['rate'] ?? ''}'));
              if (a['status'] != null) act.lines.add(_t('Status: ${a['status']}', 'الحالة: ${a['status']}'));
            }
          }
          break;
        }
      case 'create_invoice':
        {
          final p = proj();
          final quote = a['quote'] == true;
          act.badge = quote ? _t('NEW QUOTE', 'عرض سعر جديد') : _t('NEW INVOICE', 'فاتورة جديدة');
          if (p == null) {
            act.skip = true;
            act.title = '${a['project'] ?? ''}';
            act.warn = missing(_t('project', 'المشروع'), a['project']);
          } else {
            act.title = p.name;
            for (final l in _list(a['lines'])) {
              act.lines.add('• ${l['name'] ?? ''}  ·  ${_num(l['qty']) ?? 1} × ${money(_num(l['rate']) ?? 0)}');
            }
            final names = a['tasks'];
            if (names is List && names.isNotEmpty) act.lines.add(_t('Tasks: ${names.join(', ')}', 'المهام: ${names.join('، ')}'));
            if (a['lines'] == null && (names == null || (names is List && names.isEmpty))) act.lines.add(_t('From the finished tasks not yet invoiced', 'من المهام المنجزة غير المفوترة'));
            final d = _date(a['due']);
            if (d != null) act.lines.add(_t('Due: ${dPill(d)}', 'الاستحقاق: ${dPill(d)}'));
            if (_num(a['discount']) != null) act.lines.add(_t('Discount: ${money(_num(a['discount'])!)}', 'خصم: ${money(_num(a['discount'])!)}'));
            if (_num(a['tax']) != null) act.lines.add(_t('Tax: ${a['tax']}%', 'ضريبة: ${a['tax']}%'));
          }
          break;
        }
      case 'update_invoice':
      case 'record_payment':
      case 'set_invoice_status':
      case 'delete_invoice':
      case 'convert_quote':
        {
          final p = project(s, a['project']);
          final inv = invoice(s, a['invoice'], p: p);
          act.badge = switch (act.type) {
            'update_invoice' => _t('EDIT INVOICE', 'تعديل فاتورة'),
            'record_payment' => _t('PAYMENT', 'دفعة'),
            'set_invoice_status' => _t('INVOICE STATUS', 'حالة الفاتورة'),
            'convert_quote' => _t('QUOTE TO INVOICE', 'تحويل عرض السعر لفاتورة'),
            _ => _t('DELETE INVOICE', 'حذف فاتورة'),
          };
          act.danger = act.type == 'delete_invoice';
          if (inv == null) {
            act.skip = true;
            act.title = '${a['invoice'] ?? a['project'] ?? ''}';
            act.warn = missing(_t('invoice', 'الفاتورة'), a['invoice'] ?? a['project']);
          } else {
            final pr = s.project(inv.projectId);
            act.title = '${inv.code}  ·  ${pr?.name ?? ''}';
            if (act.type == 'record_payment') {
              final amt = _num(a['amount']) ?? inv.balance;
              act.lines.add(_t('${money(amt)} ${inv.cur} received', 'استلام ${money(amt)} ${inv.cur}'));
            } else if (act.type == 'set_invoice_status') {
              act.lines.add('${a['status'] ?? ''}' == 'paid' ? _t('Mark as paid', 'تحديد كمدفوعة') : _t('Mark as unpaid', 'تحديد كغير مدفوعة'));
            } else if (act.type == 'update_invoice') {
              final d = _date(a['due']);
              if (d != null) act.lines.add(_t('Due: ${dPill(d)}', 'الاستحقاق: ${dPill(d)}'));
              if (_num(a['discount']) != null) act.lines.add(_t('Discount: ${money(_num(a['discount'])!)}', 'خصم: ${money(_num(a['discount'])!)}'));
              if (_num(a['tax']) != null) act.lines.add(_t('Tax: ${a['tax']}%', 'ضريبة: ${a['tax']}%'));
              if (a['notes'] != null) act.lines.add(_t('Notes updated', 'تحديث الملاحظات'));
              for (final l in _list(a['add_lines'])) {
                act.lines.add('+ ${l['name'] ?? ''}  ·  ${_num(l['qty']) ?? 1} × ${money(_num(l['rate']) ?? 0)}');
              }
              for (final l in _list(a['edit_lines'])) {
                act.lines.add('~ ${l['match'] ?? ''}${l['name'] != null ? ' → ${l['name']}' : ''}${l['rate'] != null ? '  ·  ${money(_num(l['rate']) ?? 0)}' : ''}${l['qty'] != null ? '  ·  ×${l['qty']}' : ''}');
              }
              final rm = a['remove_lines'];
              if (rm is List) {
                for (final r in rm) {
                  act.lines.add('− $r');
                }
              }
            }
          }
          break;
        }
      case 'create_client':
        act
          ..badge = _t('NEW CLIENT', 'عميل جديد')
          ..title = '${a['name'] ?? ''}';
        for (final k in ['email', 'phone', 'city']) {
          if ('${a[k] ?? ''}'.isNotEmpty) act.lines.add('${a[k]}');
        }
        break;
      case 'update_client':
      case 'delete_client':
        {
          final c = client(s, a['client']);
          act.badge = act.type == 'delete_client' ? _t('DELETE CLIENT', 'حذف عميل') : _t('EDIT CLIENT', 'تعديل عميل');
          act.danger = act.type == 'delete_client';
          if (c == null) {
            act.skip = true;
            act.title = '${a['client'] ?? ''}';
            act.warn = missing(_t('client', 'العميل'), a['client']);
          } else {
            act.title = c.name;
            for (final k in ['name', 'email', 'phone', 'city']) {
              if (a[k] != null) act.lines.add('$k: ${a[k]}');
            }
          }
          break;
        }
      case 'add_expense':
        {
          final p = project(s, a['project']);
          act
            ..badge = _t('EXPENSE', 'مصروف')
            ..title = '${a['name'] ?? ''}'.trim().isEmpty ? _t('Expense', 'مصروف') : '${a['name']}'.trim();
          act.lines.add('${money(_num(a['amount']) ?? 0)} ${_cur(a['currency']) ?? kCurrency}${p == null ? '' : '  ·  ${p.name}'}');
          if ((_num(a['amount']) ?? 0) <= 0) {
            act.skip = true;
            act.warn = _t('No amount was given', 'لم يُذكر المبلغ');
          }
          break;
        }
      case 'add_revision':
      case 'set_revisions':
        {
          final p = project(s, a['project']);
          act.badge = _t('REVISIONS', 'التعديلات');
          if (p == null) {
            act.skip = true;
            act.title = '${a['project'] ?? ''}';
            act.warn = missing(_t('project', 'المشروع'), a['project']);
          } else {
            act.title = p.name;
            act.lines.add(act.type == 'add_revision' ? _t('+1 revision round', '+1 جولة تعديلات') : _t('Included revisions: ${_num(a['allowed'])?.toInt() ?? 0}', 'التعديلات المشمولة: ${_num(a['allowed'])?.toInt() ?? 0}'));
          }
          break;
        }
      case 'add_link':
        {
          final p = project(s, a['project']);
          act.badge = _t('LINK', 'رابط');
          act.title = '${a['name'] ?? a['url'] ?? ''}';
          if (p == null || '${a['url'] ?? ''}'.trim().isEmpty) {
            act.skip = true;
            act.warn = p == null ? missing(_t('project', 'المشروع'), a['project']) : _t('No address was given', 'لم يُذكر العنوان');
          } else {
            act.lines.add('${p.name}  ·  ${a['url']}');
          }
          break;
        }
      case 'create_doc':
        {
          final p = project(s, a['project']);
          final k = '${a['kind'] ?? 'proposal'}' == 'contract' ? 'contract' : 'proposal';
          act.badge = k == 'contract' ? _t('NEW CONTRACT', 'عقد جديد') : _t('NEW PROPOSAL', 'عرض جديد');
          if (p == null) {
            act.skip = true;
            act.title = '${a['project'] ?? ''}';
            act.warn = missing(_t('project', 'المشروع'), a['project']);
          } else {
            act.title = p.name;
            act.lines.add('${'${a['language'] ?? ''}' == 'ar' ? 'العربية' : ('${a['language'] ?? ''}' == 'en' ? 'English' : (kLang == 'ar' ? 'العربية' : 'English'))}');
          }
          break;
        }
      case 'update_doc':
        {
          final d = doc(s, a);
          act.badge = _t('EDIT DOCUMENT', 'تعديل مستند');
          if (d == null) {
            act.skip = true;
            act.title = '${a['project'] ?? a['doc'] ?? ''}';
            act.warn = _t('Could not find that document', 'لم أجد هذا المستند');
          } else {
            act.title = d.title;
            if (a['title'] != null) act.lines.add('${_t('Title', 'العنوان')}: ${a['title']}');
            if (a['section'] != null || a['text'] != null) act.lines.add('${a['section'] ?? ''}: ${a['text'] ?? ''}');
          }
          break;
        }
      case 'draft_message':
        {
          act.badge = _t('DRAFT MESSAGE', 'صياغة رسالة');
          final inv = '${a['invoice'] ?? ''}'.trim().isNotEmpty ? invoice(s, a['invoice'], p: project(s, a['project'])) : null;
          final p = project(s, a['project']) ?? (inv == null ? null : s.project(inv.projectId));
          act.title = '${a['kind'] ?? 'reminder'}${p == null ? '' : '  ·  ${p.name}'}';
          if (p == null && inv == null) {
            act.skip = true;
            act.warn = _t('Say which project or invoice the message is about', 'قل عن أي مشروع أو فاتورة الرسالة');
          }
          break;
        }
      case 'briefing':
        act
          ..badge = _t('BRIEFING', 'ملخص اليوم')
          ..title = _t('Read out today\'s briefing', 'قراءة ملخص اليوم');
        break;
      case 'set_setting':
        act
          ..badge = _t('SETTING', 'إعداد')
          ..title = '${a['key'] ?? ''}: ${a['value'] ?? ''}';
        break;
      default:
        act.skip = true;
        act.badge = _t('NOT SUPPORTED', 'غير مدعوم');
        act.title = act.type;
    }
  }

  // ------------------------------------------------------------ applying
  /// Carries out the plan and returns one result line per action.
  static List<String> apply(AiCommand cmd, AppState s) {
    final out = <String>[];
    for (final act in cmd.actions) {
      if (act.skip) {
        out.add('✗ ${act.badge}: ${act.title}');
        continue;
      }
      try {
        out.add('✓ ${_run(act, s, cmd)}');
      } catch (e) {
        out.add('✗ ${act.badge}: ${act.title}');
      }
    }
    return out;
  }

  static List<PlannedTask> _planned(AppState s, dynamic list) => [
        for (final t in _list(list))
          if ('${t['name'] ?? ''}'.trim().isNotEmpty)
            PlannedTask('${t['name']}'.trim(), due: _date(t['due']), price: (_num(t['price']) ?? 0).clamp(0, double.infinity).toDouble(), cur: _cur(t['currency']) ?? kCurrency, prio: _prio(t['priority']) ?? Prio.normal)
      ];

  static void _applyBilling(AppState s, Project p, Map<String, dynamic> a) {
    final ret = a['retainer'];
    if (ret is Map && _num(ret['amount']) != null) {
      p.retOn = true;
      p.retAmount = _num(ret['amount'])!;
      final c = _cur(ret['currency']);
      p.retCur = (c == null || c == kCurrency) ? '' : c;
      final day = _num(ret['day'])?.toInt();
      p.retDay = (day == null || day < 1 || day > 28) ? (p.retDay > 0 ? p.retDay : 1) : day;
      p.retStart ??= s.today;
    }
    final hr = a['hourly'];
    if (hr is Map && _num(hr['rate']) != null) {
      s.setHourlyOn(p, true);
      p.hrRate = _num(hr['rate'])!;
      final c = _cur(hr['currency']);
      p.hrCur = (c == null || c == kCurrency) ? '' : c;
    }
  }

  static String _run(AiAction act, AppState s, AiCommand cmd) {
    final a = act.a;
    switch (act.type) {
      case 'create_project':
        {
          final tasks = _planned(s, a['tasks']);
          final p = s.addPlannedProject(name: '${a['name'] ?? ''}', clientName: '${a['client'] ?? ''}', existing: false, tasks: tasks);
          final d = _date(a['due']);
          if (d != null) p.due = d;
          _applyBilling(s, p, a);
          s.touch();
          cmd.openProjectId = p.id;
          return _t('Project "${p.name}" created (${tasks.length} tasks)', 'تم إنشاء المشروع "${p.name}" (${tasks.length} مهام)');
        }
      case 'add_tasks':
        {
          final ex = project(s, a['project']);
          final tasks = _planned(s, a['tasks']);
          final p = s.addPlannedProject(name: ex?.name ?? '${a['project'] ?? ''}', existing: ex != null, tasks: tasks);
          cmd.openProjectId = p.id;
          return _t('${tasks.length} tasks added to "${p.name}"', 'تمت إضافة ${tasks.length} مهام إلى "${p.name}"');
        }
      case 'update_task':
        {
          final p = project(s, a['project'])!;
          final t = task(s, p, a['task'])!;
          if (a['name'] != null && '${a['name']}'.trim().isNotEmpty) t.name = '${a['name']}'.trim();
          final d = _date(a['due']);
          if (d != null) t.due = d;
          final pr = _num(a['price']);
          if (pr != null) t.price = pr < 0 ? 0 : pr;
          final c = _cur(a['currency']);
          if (c != null) t.currency = c == kCurrency ? '' : c;
          final pri = _prio(a['priority']);
          if (pri != null) t.prio = pri;
          final tm = _time(a['time']);
          if (tm != null) t.timeMin = tm;
          if (a['desc'] != null) t.desc = '${a['desc']}';
          if (a['done'] is bool && (a['done'] as bool) != t.done) s.toggleTask(p, t);
          s.refreshStatus(p);
          return _t('Task "${t.name}" updated', 'تم تعديل المهمة "${t.name}"');
        }
      case 'delete_task':
        {
          final p = project(s, a['project'])!;
          final t = task(s, p, a['task'])!;
          s.deleteTask(p, t);
          return _t('Task "${t.name}" deleted', 'تم حذف المهمة "${t.name}"');
        }
      case 'start_timer':
        {
          final p = project(s, a['project'])!;
          final t = task(s, p, a['task'])!;
          if (!p.hrOn) s.setHourlyOn(p, true);
          s.startTimer(p, t);
          return _t('Timer started on "${t.name}"', 'بدأ المؤقت على "${t.name}"');
        }
      case 'finish_timer':
        {
          final p = project(s, a['project'])!;
          final t = task(s, p, a['task'])!;
          s.finishTimer(p, t);
          return _t('Timer finished on "${t.name}"', 'انتهى المؤقت على "${t.name}"');
        }
      case 'update_project':
        {
          final p = project(s, a['project'])!;
          if (a['name'] != null && '${a['name']}'.trim().isNotEmpty) p.name = '${a['name']}'.trim();
          if (a['client'] != null) {
            final cn = '${a['client']}'.trim();
            if (cn.isEmpty) {
              p.clientId = '';
            } else {
              final c = client(s, cn) ?? s.addClient(cn);
              p.clientId = c.id;
            }
          }
          final d = _date(a['due']);
          if (d != null) p.due = d;
          _applyBilling(s, p, a);
          final st = '${a['status'] ?? ''}';
          if ((st == 'hold' && p.status == PStatus.active) || (st == 'active' && p.status == PStatus.hold)) s.toggleHold(p);
          s.touch();
          return _t('Project "${p.name}" updated', 'تم تعديل المشروع "${p.name}"');
        }
      case 'delete_project':
        {
          final p = project(s, a['project'])!;
          s.deleteProject(p.id);
          return _t('Project "${p.name}" moved to the trash', 'تم نقل المشروع "${p.name}" إلى المحذوفات');
        }
      case 'create_invoice':
        {
          final p = project(s, a['project'])!;
          final quote = a['quote'] == true;
          final lines = [
            for (final l in _list(a['lines']))
              if ('${l['name'] ?? ''}'.trim().isNotEmpty) Line('${l['name']}'.trim().toUpperCase(), _num(l['qty']) ?? 1, _num(l['rate']) ?? 0)
          ];
          Invoice? inv;
          if (lines.isNotEmpty) {
            inv = s.makeInvoice(p, quote: quote, lines: lines, currency: _cur(a['currency']), due: _date(a['due']));
          } else {
            inv = quote ? s.newQuote(p) : s.newInvoice(p);
            if (inv != null) {
              final want = a['tasks'];
              final all = want is List && want.any((e) => '$e' == '*');
              final extra = <Task>[];
              if (all) {
                extra.addAll(p.tasks.where((t) => !t.invoiced));
              } else if (want is List) {
                for (final n in want) {
                  final t = task(s, p, n);
                  if (t != null) extra.add(t);
                }
              }
              for (final t in extra) {
                if (inv.lines.any((l) => l.taskId == t.id)) continue;
                if (!quote && t.invoiced) continue;
                s.addTaskToInvoice(inv, t);
              }
            }
          }
          if (inv == null) return _t('Nothing to invoice in "${p.name}"', 'لا يوجد ما يُفوتر في "${p.name}"');
          final d = _date(a['due']);
          if (d != null) inv.due = d;
          final disc = _num(a['discount']);
          if (disc != null) inv.discount = disc;
          final tax = _num(a['tax']);
          if (tax != null) inv.taxPct = tax;
          if (a['notes'] != null) inv.notes = '${a['notes']}';
          s.touch();
          return _t('${quote ? 'Quote' : 'Invoice'} ${inv.code} created for "${p.name}"', '${quote ? 'عرض السعر' : 'الفاتورة'} ${inv.code} لـ "${p.name}"');
        }
      case 'update_invoice':
        {
          final inv = invoice(s, a['invoice'], p: project(s, a['project']))!;
          final d = _date(a['due']);
          if (d != null) inv.due = d;
          final disc = _num(a['discount']);
          if (disc != null) inv.discount = disc < 0 ? 0 : disc;
          final tax = _num(a['tax']);
          if (tax != null) inv.taxPct = tax < 0 ? 0 : tax;
          if (a['notes'] != null) inv.notes = '${a['notes']}';
          final c = _cur(a['currency']);
          if (c != null) inv.currency = c == kCurrency ? '' : c;
          for (final l in _list(a['add_lines'])) {
            final n = '${l['name'] ?? ''}'.trim();
            if (n.isNotEmpty) inv.lines.add(Line(n.toUpperCase(), _num(l['qty']) ?? 1, _num(l['rate']) ?? 0));
          }
          for (final l in _list(a['edit_lines'])) {
            final ln = _best<Line>(inv.lines, '${l['match'] ?? ''}', (x) => x.name);
            if (ln == null) continue;
            if (l['name'] != null && '${l['name']}'.trim().isNotEmpty) ln.name = '${l['name']}'.trim().toUpperCase();
            final q = _num(l['qty']);
            if (q != null) ln.qty = q;
            final r = _num(l['rate']);
            if (r != null) ln.rate = r;
          }
          final rm = a['remove_lines'];
          if (rm is List) {
            for (final r in rm) {
              final ln = _best<Line>(inv.lines, '$r', (x) => x.name);
              if (ln != null) s.removeInvoiceLine(inv, ln);
            }
          }
          s.touch();
          return _t('${inv.code} updated', 'تم تعديل ${inv.code}');
        }
      case 'record_payment':
        {
          final inv = invoice(s, a['invoice'], p: project(s, a['project']))!;
          final amt = _num(a['amount']) ?? inv.balance;
          s.addPayment(inv, amt, _date(a['date']) ?? s.today);
          return _t('Payment of ${money(amt)} ${inv.cur} recorded on ${inv.code}', 'تم تسجيل دفعة ${money(amt)} ${inv.cur} على ${inv.code}');
        }
      case 'set_invoice_status':
        {
          final inv = invoice(s, a['invoice'], p: project(s, a['project']))!;
          final paid = '${a['status'] ?? ''}' == 'paid';
          s.setPaid(inv, paid);
          return paid ? _t('${inv.code} marked as paid', '${inv.code} مدفوعة') : _t('${inv.code} marked as unpaid', '${inv.code} غير مدفوعة');
        }
      case 'delete_invoice':
        {
          final inv = invoice(s, a['invoice'], p: project(s, a['project']))!;
          final code = inv.code;
          s.deleteInvoice(inv);
          return _t('$code deleted', 'تم حذف $code');
        }
      case 'convert_quote':
        {
          final inv = invoice(s, a['invoice'], p: project(s, a['project']))!;
          if (!inv.quote) return _t('${inv.code} is already an invoice', '${inv.code} فاتورة بالفعل');
          s.convertQuote(inv);
          return _t('Quote became invoice ${inv.code}', 'تحول عرض السعر إلى الفاتورة ${inv.code}');
        }
      case 'create_client':
        {
          final n = '${a['name'] ?? ''}'.trim();
          if (n.isEmpty) throw StateError('no name');
          s.addClient(n, email: '${a['email'] ?? ''}', phone: '${a['phone'] ?? ''}', city: '${a['city'] ?? ''}');
          return _t('Client "$n" added', 'تمت إضافة العميل "$n"');
        }
      case 'update_client':
        {
          final c = client(s, a['client'])!;
          if (a['name'] != null && '${a['name']}'.trim().isNotEmpty) c.name = '${a['name']}'.trim();
          if (a['email'] != null) c.email = '${a['email']}';
          if (a['phone'] != null) c.phone = '${a['phone']}';
          if (a['city'] != null) c.city = '${a['city']}';
          s.touch();
          return _t('Client "${c.name}" updated', 'تم تعديل العميل "${c.name}"');
        }
      case 'delete_client':
        {
          final c = client(s, a['client'])!;
          s.deleteClient(c.id);
          return _t('Client "${c.name}" deleted', 'تم حذف العميل "${c.name}"');
        }
      case 'add_expense':
        {
          final p = project(s, a['project']);
          final n = '${a['name'] ?? ''}'.trim();
          final amt = _num(a['amount']) ?? 0;
          s.addExpense(projectId: p?.id ?? '', name: n.isEmpty ? _t('Expense', 'مصروف') : n, amount: amt, currency: _cur(a['currency']) ?? kCurrency, date: _date(a['date']) ?? DateTime.now(), category: '${a['category'] ?? ''}'.toUpperCase());
          return _t('Expense added: ${money(amt)}', 'تم تسجيل مصروف: ${money(amt)}');
        }
      case 'add_revision':
        {
          final p = project(s, a['project'])!;
          s.addRevision(p, 1);
          final extra = p.revAllowed > 0 && p.revUsed > p.revAllowed;
          return _t('Revision ${p.revUsed}${p.revAllowed > 0 ? '/${p.revAllowed}' : ''} on "${p.name}"${extra ? ' (over the included rounds)' : ''}', 'تعديل ${p.revUsed}${p.revAllowed > 0 ? '/${p.revAllowed}' : ''} على "${p.name}"${extra ? ' (زيادة عن المشمول)' : ''}');
        }
      case 'set_revisions':
        {
          final p = project(s, a['project'])!;
          s.setRevisionsAllowed(p, (_num(a['allowed']) ?? 0).toInt());
          return _t('"${p.name}" includes ${p.revAllowed} revisions', '"${p.name}" يشمل ${p.revAllowed} تعديلات');
        }
      case 'add_link':
        {
          final p = project(s, a['project'])!;
          final u = '${a['url']}'.trim();
          s.addLink(p, ProjLink('${a['name'] ?? ''}'.trim().isEmpty ? u : '${a['name']}'.trim(), u));
          return _t('Link added to "${p.name}"', 'تمت إضافة رابط إلى "${p.name}"');
        }
      case 'create_doc':
        {
          final p = project(s, a['project'])!;
          final lang = '${a['language'] ?? ''}' == 'ar' ? 'ar' : ('${a['language'] ?? ''}' == 'en' ? 'en' : kLang);
          Invoice? q;
          for (final i in s.invoicesOf(p.id)) {
            if (i.quote) q = i;
          }
          final d = '${a['kind'] ?? ''}' == 'contract' ? DocTemplates.contract(s, p, lang: lang) : DocTemplates.proposal(s, p, quote: q, lang: lang);
          s.addDoc(d);
          return _t('${d.kind == 'contract' ? 'Contract' : 'Proposal'} created for "${p.name}"', 'تم إنشاء ${d.kind == 'contract' ? 'عقد' : 'عرض'} لمشروع "${p.name}"');
        }
      case 'update_doc':
        {
          final d = doc(s, a)!;
          if (a['title'] != null && '${a['title']}'.trim().isNotEmpty) d.title = '${a['title']}'.trim();
          final txt = a['text'] == null ? null : '${a['text']}'.trim();
          if (txt != null) {
            final key = '${a['section'] ?? ''}'.trim();
            DocSection? sec = key.isEmpty ? null : _best<DocSection>(d.sections, key, (x) => x.title, min: 30);
            final append = '${a['mode'] ?? ''}' == 'append';
            if (sec == null) {
              d.sections.add(DocSection(key.isEmpty ? _t('Note', 'ملاحظة') : key, txt));
            } else {
              sec.body = append ? '${sec.body}\n$txt' : txt;
            }
          }
          d.at = DateTime.now();
          s.touch();
          return _t('Document "${d.title}" updated', 'تم تعديل المستند "${d.title}"');
        }
      case 'draft_message':
        {
          final lang = '${a['language'] ?? ''}' == 'ar' ? 'ar' : ('${a['language'] ?? ''}' == 'en' ? 'en' : kLang);
          final kind = Msg.kinds.contains('${a['kind']}') ? '${a['kind']}' : 'reminder';
          final tone = ['friendly', 'firm', 'final'].contains('${a['tone']}') ? '${a['tone']}' : 'friendly';
          final inv = '${a['invoice'] ?? ''}'.trim().isNotEmpty ? invoice(s, a['invoice'], p: project(s, a['project'])) : null;
          final p = project(s, a['project']) ?? (inv == null ? null : s.project(inv.projectId))!;
          String text;
          if (kind == 'reminder' && inv != null && !inv.quote) {
            text = Msg.forInvoice(s, inv, tone: tone, lang: lang);
          } else {
            Invoice? q = inv;
            if (q == null) {
              for (final i in s.invoicesOf(p.id)) {
                if (kind != 'followup' || i.quote) q = i;
              }
            }
            text = Msg.build(
              kind: kind,
              lang: lang,
              tone: tone,
              client: p.client,
              code: q?.code ?? '',
              amount: q == null ? '' : '${money(q.total)} ${q.cur}',
              due: dPill(_date(a['new_date']) ?? p.due),
              project: p.name,
              me: s.profile.name,
              payInfo: s.profile.payInfo,
            );
          }
          cmd.draft = {'title': kind.toUpperCase(), 'text': text, 'phone': p.phone, 'email': p.email, 'subject': p.name};
          return _t('Message ready for ${p.client.isEmpty ? p.name : p.client}', 'الرسالة جاهزة لـ ${p.client.isEmpty ? p.name : p.client}');
        }
      case 'briefing':
        cmd.speak = Briefing.text(s);
        return _t('Reading your briefing', 'بقرأ لك ملخص اليوم');
      case 'set_setting':
        {
          final k = '${a['key'] ?? ''}'.toLowerCase();
          final v = '${a['value'] ?? ''}'.toLowerCase();
          if (k == 'appearance' && ['light', 'dark', 'auto'].contains(v)) {
            s.setAppearance(mode: v);
            return _t('Appearance: $v', 'المظهر: $v');
          }
          if (k == 'language' && (v == 'ar' || v == 'en')) {
            s.setLang(v);
            return _t('Language changed', 'تم تغيير اللغة');
          }
          if (k == 'currency' && kCurrencies.contains(v.toUpperCase())) {
            s.setCurrency(v.toUpperCase());
            return _t('Currency: ${v.toUpperCase()}', 'العملة: ${v.toUpperCase()}');
          }
          if (k == 'payment_terms') {
            final n = int.tryParse(v);
            if (n != null) {
              s.setDueDays(n);
              return _t('Payment terms: $n days', 'مدة السداد: $n يوم');
            }
          }
          throw StateError('unsupported setting');
        }
    }
    throw StateError('unknown action');
  }
}
