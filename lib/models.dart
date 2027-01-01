import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'rates.dart';
import 'notifier.dart';
import 'l10n.dart' show rebuildAll;
import 'extras.dart';
import 'device_extras.dart';

enum PStatus { active, hold, done }

enum Prio { urgent, normal, low }

String prioLabel(Prio p) => p == Prio.urgent ? 'URGENT' : (p == Prio.normal ? 'NORMAL' : 'LOW');
Color prioBg(Prio p) => p == Prio.urgent ? C.red : (p == Prio.normal ? C.amber : C.teal);
Color prioFg(Prio p) => p == Prio.urgent ? Colors.white : C.navy;

const kTrashDays = 30;

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _dt(dynamic ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);

class Task {
  final String id;
  String name;
  bool done;
  DateTime due;
  Prio prio;
  String desc;
  double price;
  bool invoiced;
  String currency; // '' = the space currency
  bool extra; // a separately priced task inside a retainer project
  int? timeMin; // reminder time as minutes after midnight (null = no reminder)
  DateTime? doneAt;
  String repeat; // '' | 'daily' | 'weekly' | 'monthly'
  bool spawned; // the next repeat was already created
  int spentMs; // time already counted (hourly projects)
  DateTime? timerStart; // set while the timer is running
  List<List<int>> log = []; // finished work sessions [startMs, endMs]
  bool get running => timerStart != null;
  int get elapsedMs => spentMs + (timerStart == null ? 0 : DateTime.now().difference(timerStart!).inMilliseconds);
  String get cur => currency.isEmpty ? kCurrency : currency;
  Task({
    required this.id,
    required this.name,
    this.done = false,
    required this.due,
    this.prio = Prio.normal,
    this.desc = '',
    this.price = 0,
    this.invoiced = false,
    this.currency = '',
    this.extra = false,
    this.timeMin,
    this.doneAt,
    this.repeat = '',
    this.spawned = false,
    this.spentMs = 0,
    this.timerStart,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'spent': spentMs,
        'tstart': timerStart?.millisecondsSinceEpoch,
        'log': log,
        'cur': currency,
        'extra': extra,
        'tm': timeMin,
        'doneAt': doneAt?.millisecondsSinceEpoch,
        'rep': repeat,
        'sp': spawned,
        'done': done,
        'due': due.millisecondsSinceEpoch,
        'prio': prio.index,
        'desc': desc,
        'price': price,
        'invoiced': invoiced,
      };

  static Task _withLog(Task t, Map<String, dynamic> j) {
    t.log = ((j['log'] ?? []) as List).map((e) => (e as List).map((x) => (x as num).toInt()).toList()).toList();
    return t;
  }

  factory Task.fromJson(Map<String, dynamic> j) => _withLog(Task(
        id: j['id'] as String,
        name: j['name'] as String,
        done: j['done'] as bool,
        due: _dt(j['due']),
        prio: Prio.values[j['prio'] as int],
        desc: (j['desc'] ?? '') as String,
        price: (j['price'] as num).toDouble(),
        invoiced: (j['invoiced'] ?? false) as bool,
        currency: (j['cur'] ?? '') as String,
        extra: (j['extra'] ?? false) as bool,
        timeMin: j['tm'] as int?,
        doneAt: j['doneAt'] == null ? null : _dt(j['doneAt']),
        repeat: (j['rep'] ?? '') as String,
        spawned: (j['sp'] ?? false) as bool,
        spentMs: ((j['spent'] ?? 0) as num).toInt(),
        timerStart: j['tstart'] == null ? null : _dt(j['tstart']),
      ), j);
}

class Line {
  String name;
  double qty;
  double rate;
  String? taskId;
  String? retKey; // set on the monthly retainer line ('yyyy-mm')
  Line(this.name, this.qty, this.rate, {this.taskId, this.retKey});
  double get total => qty * rate;

  Map<String, dynamic> toJson() => {'name': name, 'qty': qty, 'rate': rate, 'taskId': taskId, 'retKey': retKey};
  factory Line.fromJson(Map<String, dynamic> j) =>
      Line(j['name'] as String, (j['qty'] as num).toDouble(), (j['rate'] as num).toDouble(), taskId: j['taskId'] as String?, retKey: j['retKey'] as String?);
}

/// One payment received on an invoice (an invoice can be paid in several parts).
/// One task proposed by the AI assistant (not saved yet).
class PlannedTask {
  String name;
  DateTime? due;
  double price;
  String cur;
  Prio prio;
  PlannedTask(this.name, {this.due, this.price = 0, this.cur = '', this.prio = Prio.normal});
}

class Payment {
  double amount;
  DateTime at;
  Payment(this.amount, this.at);
  Map<String, dynamic> toJson() => {'a': amount, 't': at.millisecondsSinceEpoch};
  factory Payment.fromJson(Map<String, dynamic> j) => Payment((j['a'] as num).toDouble(), _dt(j['t']));
}

class Invoice {
  final String id;
  int number;
  final String projectId;
  final String spaceId;
  DateTime due;
  List<Line> lines;
  String currency; // '' = the space currency
  List<Payment> payments;
  double discount; // amount taken off the subtotal
  double taxPct; // tax / VAT in percent
  String notes;
  bool quote; // a price offer that is not an invoice yet
  bool attCv; // quote: send the CV along
  bool attPf; // quote: send the portfolio along
  String get cur => currency.isEmpty ? kCurrency : currency;
  Invoice({
    required this.id,
    required this.number,
    required this.projectId,
    required this.spaceId,
    required this.due,
    required this.lines,
    this.currency = '',
    List<Payment>? payments,
    this.discount = 0,
    this.taxPct = 0,
    this.notes = '',
    this.quote = false,
    this.attCv = false,
    this.attPf = false,
  }) : payments = payments ?? [];

  double get subtotal => lines.fold(0.0, (a, l) => a + l.total);
  double get discountAmt => math.min(math.max(discount, 0.0), subtotal);
  double get taxAmt => (subtotal - discountAmt) * taxPct / 100;
  double get total => subtotal - discountAmt + taxAmt;
  double get paidAmount => payments.fold(0.0, (a, p) => a + p.amount);
  double get balance => math.max(0.0, total - paidAmount);
  bool get paid => !quote && total > 0 && balance < 0.005;
  bool get partial => !quote && !paid && paidAmount > 0.005;
  bool overdueOn(DateTime today) => !quote && !paid && dayOf(due).isBefore(today);
  String get code => quote ? 'Q-${number.toString().padLeft(4, '0')}' : '#${number.toString().padLeft(4, '0')}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'number': number,
        'projectId': projectId,
        'spaceId': spaceId,
        'due': due.millisecondsSinceEpoch,
        'paid': paid,
        'cur': currency,
        'lines': lines.map((l) => l.toJson()).toList(),
        'pay': payments.map((p) => p.toJson()).toList(),
        'disc': discount,
        'tax': taxPct,
        'notes': notes,
        'quote': quote,
        'acv': attCv,
        'apf': attPf,
      };

  factory Invoice.fromJson(Map<String, dynamic> j) {
    final inv = Invoice(
      id: j['id'] as String,
      number: j['number'] as int,
      projectId: j['projectId'] as String,
      spaceId: j['spaceId'] as String,
      due: _dt(j['due']),
      lines: (j['lines'] as List).map((e) => Line.fromJson(e as Map<String, dynamic>)).toList(),
      currency: (j['cur'] ?? '') as String,
      payments: ((j['pay'] ?? []) as List).map((e) => Payment.fromJson(e as Map<String, dynamic>)).toList(),
      discount: ((j['disc'] ?? 0) as num).toDouble(),
      taxPct: ((j['tax'] ?? 0) as num).toDouble(),
      notes: (j['notes'] ?? '') as String,
      quote: (j['quote'] ?? false) as bool,
      attCv: (j['acv'] ?? false) as bool,
      attPf: (j['apf'] ?? false) as bool,
    );
    // invoices saved before partial payments existed: "paid" meant fully paid
    if ((j['paid'] ?? false) as bool && inv.payments.isEmpty && inv.total > 0) {
      inv.payments.add(Payment(inv.total, inv.due));
    }
    return inv;
  }
}

/// Label and colours of an invoice's status pill.
({String label, Color bg, Color fg}) invStatus(Invoice inv, DateTime today) {
  if (inv.quote) return (label: 'QUOTE', bg: C.cream, fg: C.navy);
  if (inv.paid) return (label: 'PAID', bg: C.navy, fg: Colors.white);
  if (inv.overdueOn(today)) return (label: 'OVERDUE', bg: C.red, fg: Colors.white);
  if (inv.partial) return (label: 'PARTIAL', bg: C.limeBright, fg: C.navy);
  return (label: 'UNPAID', bg: C.teal, fg: C.ink);
}

class Client {
  static final List<Client> all = [];
  static Client? byId(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }

  final String id;
  String name;
  String email;
  String phone;
  String city;
  Client({required this.id, required this.name, this.email = '', this.phone = '', this.city = ''});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'phone': phone, 'city': city};
  factory Client.fromJson(Map<String, dynamic> j) => Client(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        city: (j['city'] ?? '') as String,
      );
}

class Project {
  final String id;
  final String spaceId;
  String name;
  String clientId;
  PStatus status;
  DateTime due;
  List<String> notes;
  List<Task> tasks;
  DateTime? deletedAt;
  // only used to migrate data saved by older versions
  String legacyClient;
  String legacyCity;
  String legacyPhone;
  // monthly retainer: a task is added on the billing day of every month
  bool retOn;
  double retAmount;
  String retCur; // '' = the space currency
  int retDay;
  DateTime? retStart;
  DateTime? retEnd;
  String retLast; // 'yyyy-mm' of the last month a task was added for
  bool hrOn; // hourly billing: tasks are timed and priced by the hour
  double hrRate;
  String hrCur; // '' = the space currency
  int revAllowed = 0; // revision rounds agreed with the client (0 = not tracked)
  int revUsed = 0;
  List<ProjLink> links = [];
  String get hrCurrency => hrCur.isEmpty ? kCurrency : hrCur;
  String get retCurrency => retCur.isEmpty ? kCurrency : retCur;
  Project({
    required this.id,
    required this.spaceId,
    required this.name,
    this.clientId = '',
    this.status = PStatus.active,
    required this.due,
    List<String>? notes,
    List<Task>? tasks,
    this.deletedAt,
    this.legacyClient = '',
    this.legacyCity = '',
    this.legacyPhone = '',
    this.retOn = false,
    this.retAmount = 0,
    this.retCur = '',
    this.retDay = 1,
    this.retStart,
    this.retEnd,
    this.retLast = '',
    this.hrOn = false,
    this.hrRate = 0,
    this.hrCur = '',
  })  : notes = notes ?? [],
        tasks = tasks ?? [];

  Client? get clientObj => Client.byId(clientId);
  String get client => clientObj?.name ?? '';
  String get city => clientObj?.city ?? '';
  String get phone => clientObj?.phone ?? '';
  String get email => clientObj?.email ?? '';
  bool get trashed => deletedAt != null;

  int get doneCount => tasks.where((t) => t.done).length;
  double get progress => tasks.isEmpty ? 0 : doneCount / tasks.length;
  Task? task(String id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'spaceId': spaceId,
        'name': name,
        'clientId': clientId,
        'status': status.index,
        'due': due.millisecondsSinceEpoch,
        'notes': notes,
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'deleted': deletedAt?.millisecondsSinceEpoch,
        'retOn': retOn,
        'retAmount': retAmount,
        'retCur': retCur,
        'retDay': retDay,
        'retStart': retStart?.millisecondsSinceEpoch,
        'retEnd': retEnd?.millisecondsSinceEpoch,
        'retLast': retLast,
        'hrOn': hrOn,
        'hrRate': hrRate,
        'hrCur': hrCur,
        'ra': revAllowed,
        'ru': revUsed,
        'lk': links.map((e) => e.toJson()).toList(),
      };

  static Project _withExtras(Project p, Map<String, dynamic> j) {
    p.revAllowed = ((j['ra'] ?? 0) as num).toInt();
    p.revUsed = ((j['ru'] ?? 0) as num).toInt();
    p.links = ((j['lk'] ?? []) as List).map((e) => ProjLink.fromJson(e as Map<String, dynamic>)).toList();
    return p;
  }

  factory Project.fromJson(Map<String, dynamic> j) => _withExtras(Project(
        id: j['id'] as String,
        spaceId: j['spaceId'] as String,
        name: j['name'] as String,
        clientId: (j['clientId'] ?? '') as String,
        status: PStatus.values[j['status'] as int],
        due: _dt(j['due']),
        notes: (j['notes'] as List).map((e) => e as String).toList(),
        tasks: (j['tasks'] as List).map((e) => Task.fromJson(e as Map<String, dynamic>)).toList(),
        deletedAt: j['deleted'] == null ? null : _dt(j['deleted']),
        legacyClient: (j['client'] ?? '') as String,
        legacyCity: (j['city'] ?? '') as String,
        legacyPhone: (j['phone'] ?? '') as String,
        retOn: (j['retOn'] ?? false) as bool,
        retAmount: ((j['retAmount'] ?? 0) as num).toDouble(),
        retCur: (j['retCur'] ?? '') as String,
        retDay: (j['retDay'] ?? 1) as int,
        retStart: j['retStart'] == null ? null : _dt(j['retStart']),
        retEnd: j['retEnd'] == null ? null : _dt(j['retEnd']),
        retLast: (j['retLast'] ?? '') as String,
        hrOn: (j['hrOn'] ?? false) as bool,
        hrRate: ((j['hrRate'] ?? 0) as num).toDouble(),
        hrCur: (j['hrCur'] ?? '') as String,
      ), j);
}

class Profile {
  String name;
  String city;
  String phone;
  String email;
  String title;
  String avatar; // base64 image, empty when none
  String logo; // base64 logo shown on invoices
  String payInfo; // bank / payment details shown on invoices
  String terms; // default notes of a new invoice
  String cvPath, cvName, pfPath, pfName; // CV and portfolio files kept in the app
  String sig; // base64 PNG of the drawn signature (transparent background), empty when none
  Profile(this.name, this.city, this.phone, {this.cvPath = '', this.cvName = '', this.pfPath = '', this.pfName = '', this.email = '', this.title = '', this.avatar = '', this.logo = '', this.payInfo = '', this.terms = '', this.sig = ''});

  Uint8List? get sigBytes {
    if (sig.isEmpty) return null;
    try {
      return base64Decode(sig);
    } catch (_) {
      return null;
    }
  }

  Uint8List? get logoBytes {
    if (logo.isEmpty) return null;
    try {
      return base64Decode(logo);
    } catch (_) {
      return null;
    }
  }

  Uint8List? get photo {
    if (avatar.isEmpty) return null;
    try {
      return base64Decode(avatar);
    } catch (_) {
      return null;
    }
  }
}

/// colorIdx doubles as the theme index (see kPalettes).
class Space {
  final String id;
  String name;
  String user;
  int colorIdx;
  // settings that belong to this space only
  String currency;
  int dueDays;
  bool alerts;
  Space(this.id, this.name, this.user, this.colorIdx, {this.currency = 'EGP', this.dueDays = 14, this.alerts = true});
  Palette get palette => kPalettes[colorIdx % kPalettes.length];
  Color get color => palette.teal;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'user': user, 'c': colorIdx, 'cur': currency, 'due': dueDays, 'al': alerts};
  factory Space.fromJson(Map<String, dynamic> j) => Space(
        j['id'] as String,
        j['name'] as String,
        j['user'] as String,
        j['c'] as int,
        currency: (j['cur'] ?? 'EGP') as String,
        dueDays: (j['due'] ?? 14) as int,
        alerts: (j['al'] ?? true) as bool,
      );
}

class BackupInfo {
  final String id;
  final DateTime at;
  final bool auto;
  final int projects;
  final int tasks;
  final int invoices;
  final int clients;
  final String data;
  BackupInfo({required this.id, required this.at, required this.auto, required this.projects, required this.tasks, required this.invoices, required this.clients, required this.data});
  double get sizeKb => data.length / 1024;

  Map<String, dynamic> toJson() => {'id': id, 'at': at.millisecondsSinceEpoch, 'auto': auto, 'p': projects, 't': tasks, 'i': invoices, 'c': clients, 'data': data};
  factory BackupInfo.fromJson(Map<String, dynamic> j) => BackupInfo(
        id: j['id'] as String,
        at: _dt(j['at']),
        auto: j['auto'] as bool,
        projects: j['p'] as int,
        tasks: j['t'] as int,
        invoices: j['i'] as int,
        clients: j['c'] as int,
        data: j['data'] as String,
      );
}

class TaskRef {
  final Project p;
  final Task t;
  TaskRef(this.p, this.t);
}

class AppState extends ChangeNotifier {
  AppState();

  static const _key = 'sabaar_data_v1';
  static const _bKey = 'sabaar_backups_v1';

  Profile profile = Profile('Abdullah Abdeen', 'Cairo, Egypt', '+20 10 1455 9799');
  final List<Project> allProjects = [];
  final List<Invoice> allInvoices = [];
  final List<Expense> allExpenses = [];
  final List<DocItem> allDocs = [];
  final List<Space> spaces = [];
  final List<BackupInfo> backups = [];
  String currentSpace = '';
  int tab = 0;
  int _n = 0;
  Timer? _timer;
  bool _loaded = false;

  // settings
  // currency, payment terms and alerts live on each Space; haptics and auto-backup are global
  bool haptics = true;
  bool autoBackup = true;
  // notifications (global)
  bool notifMorning = true;
  int notifMorningMin = 9 * 60;
  bool notifEvening = true;
  int notifEveningMin = 20 * 60;
  bool notifTasks = true;
  bool notifInvoices = true;
  bool notifLate = true;
  bool notifAsked = false;
  bool calSync = false; // write timed tasks into the phone calendar
  bool appLock = false; // ask for the phone's fingerprint / PIN
  int lockAfterSec = 30;
  String look = 'classic'; // 'classic' or 'neo'
  bool voiceAuto = true; // send what was said as soon as the speaking stops
  // appearance (global): 'light', 'dark' or 'auto' (dark between darkFromMin and darkToMin)
  String themeMode = 'light';
  int wallpaper = 0;
  int themeIdx = -1; // app-wide colour theme (index into kPalettes); -1 = not chosen yet
  int darkFromMin = 19 * 60;
  int darkToMin = 6 * 60;
  Timer? _themeTimer;
  bool _lastDark = false;

  String neoMode = 'dark'; // the NEO look has its own light / dark / auto choice
  String get modeNow => look == 'neo' ? neoMode : themeMode;
  /// sets the global flags: classic dark uses the colour filter, NEO has real dark and light palettes
  void _applyDark(bool d) {
    kDark = d && look != 'neo';
    kNeoLight = look == 'neo' && !d;
  }

  bool get isDarkNow {
    if (modeNow == 'dark') return true;
    if (modeNow == 'light') return false;
    final n = DateTime.now();
    final m = n.hour * 60 + n.minute;
    return darkFromMin > darkToMin ? (m >= darkFromMin || m < darkToMin) : (m >= darkFromMin && m < darkToMin);
  }

  void _checkDark() {
    final d = isDarkNow;
    if (d == _lastDark) return;
    _lastDark = d;
    _applyDark(d);
    notifyListeners();
    rebuildAll();
  }

  void setWallpaper(int n) {
    wallpaper = (n >= 1 && n <= kBgCount) ? n : 0;
    kWallpaper.value = wallpaper;
    notifyListeners();
  }

  void setAppearance({String? mode, int? from, int? to}) {
    if (mode != null) {
      if (look == 'neo') {
        neoMode = mode;
      } else {
        themeMode = mode;
      }
    }
    if (from != null) darkFromMin = from;
    if (to != null) darkToMin = to;
    _lastDark = isDarkNow;
    _applyDark(_lastDark);
    notifyListeners();
    rebuildAll();
  }
  String lang = 'en'; // 'en' or 'ar'
  // AI assistant (voice -> project and tasks). The key is kept apart from the data so backups never contain it.
  String groqKey = '';
  String voiceLocale = 'auto'; // 'auto' | 'ar-EG' | 'ar-SA' | 'ar-AE' | 'en-US'
  String voiceEngine = 'whisper'; // 'whisper' (Groq, needs the key) | 'device' (phone recognizer)
  String get currency => space.currency;
  int get dueDays => space.dueDays;
  bool get alerts => space.alerts;

  // calendar day filter (null = show everything / today view)
  DateTime? filterDay;

  String _id() => '${DateTime.now().microsecondsSinceEpoch}_${_n++}';
  DateTime get today => dayOf(DateTime.now());

  // ---------- persistence ----------
  @override
  void notifyListeners() {
    super.notifyListeners();
    if (!_loaded) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 350), _save);
  }

  void touch() => notifyListeners();

  Future<void> setGroqKey(String k) async {
    groqKey = k.trim();
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('sabaar_groq', groqKey);
    } catch (_) {}
  }

  void setVoiceEngine(String v) {
    voiceEngine = v;
    notifyListeners();
  }

  void setVoiceLocale(String v) {
    voiceLocale = v;
    notifyListeners();
  }

  /// Creates (or extends) a project from a plan made by the AI assistant and returns it.
  Project addPlannedProject({required String name, String clientName = '', bool existing = false, required List<PlannedTask> tasks}) {
    Project? p;
    final key = name.trim().toLowerCase();
    if (key.isNotEmpty) {
      for (final x in projects) {
        if (x.name.trim().toLowerCase() == key) {
          p = x;
          break;
        }
      }
    }
    final made = tasks
        .map((t) => Task(
              id: _id(),
              name: t.name,
              due: t.due ?? today.add(const Duration(days: 1)),
              prio: t.prio,
              price: t.price,
              currency: t.cur == kCurrency ? '' : t.cur,
            ))
        .toList();
    if (p == null) {
      var last = today.add(const Duration(days: 7));
      for (final t in made) {
        if (t.due.isAfter(last)) last = t.due;
      }
      p = Project(id: _id(), spaceId: currentSpace, name: name.trim().isEmpty ? 'New Project' : name.trim(), due: last, tasks: made);
      final cn = clientName.trim().toLowerCase();
      if (cn.isNotEmpty) {
        Client? c;
        for (final x in Client.all) {
          if (x.name.trim().toLowerCase() == cn) c = x;
        }
        p.clientId = (c ?? _addClientRaw(clientName.trim())).id;
      }
      allProjects.insert(0, p);
    } else {
      p.tasks.addAll(made);
    }
    _syncStatus(p);
    notifyListeners();
    return p;
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(_toJson()));
      await p.setString(_bKey, jsonEncode(backups.map((b) => b.toJson()).toList()));
    } catch (_) {}
    Notifier.sync(this);
    DeviceSync.push(this);
  }

  Map<String, dynamic> _toJson() => {
        'profile': {'n': profile.name, 'c': profile.city, 'p': profile.phone, 'e': profile.email, 't': profile.title, 'a': profile.avatar, 'lg': profile.logo, 'pi': profile.payInfo, 'tm': profile.terms, 'cv': profile.cvPath, 'cvn': profile.cvName, 'pf': profile.pfPath, 'pfn': profile.pfName, 'sg': profile.sig},
        'cur': currentSpace,
        'spaces': spaces.map((s) => s.toJson()).toList(),
        'projects': allProjects.map((p) => p.toJson()).toList(),
        'invoices': allInvoices.map((i) => i.toJson()).toList(),
        'clients': Client.all.map((c) => c.toJson()).toList(),
        'expenses': allExpenses.map((e) => e.toJson()).toList(),
        'docs': allDocs.map((e) => e.toJson()).toList(),
        'settings': {
          'cs': calSync,
          'lk': look,
          'alk': appLock,
          'lka': lockAfterSec,
          'va': voiceAuto,
          'hap': haptics,
          'auto': autoBackup,
          'lang': lang,
          'nm': notifMorning,
          'nmm': notifMorningMin,
          'ne': notifEvening,
          'nem': notifEveningMin,
          'nt': notifTasks,
          'ni': notifInvoices,
          'nl': notifLate,
          'vl': voiceLocale,
          've': voiceEngine,
          'na': notifAsked,
          'thm': themeMode,
          'nmd': neoMode,
          'wp': wallpaper,
          'th': themeIdx,
          'dfm': darkFromMin,
          'dtm': darkToMin,
        },
      };

  void _fromJson(Map<String, dynamic> j) {
    final pr = j['profile'] as Map<String, dynamic>;
    profile = Profile(
      (pr['n'] ?? '') as String,
      (pr['c'] ?? '') as String,
      (pr['p'] ?? '') as String,
      email: (pr['e'] ?? '') as String,
      title: (pr['t'] ?? '') as String,
      avatar: (pr['a'] ?? '') as String,
      logo: (pr['lg'] ?? '') as String,
      payInfo: (pr['pi'] ?? '') as String,
      terms: (pr['tm'] ?? '') as String,
      cvPath: (pr['cv'] ?? '') as String,
      cvName: (pr['cvn'] ?? '') as String,
      pfPath: (pr['pf'] ?? '') as String,
      pfName: (pr['pfn'] ?? '') as String,
      sig: (pr['sg'] ?? '') as String,
    );
    currentSpace = (j['cur'] ?? '') as String;
    spaces
      ..clear()
      ..addAll((j['spaces'] as List).map((e) => Space.fromJson(e as Map<String, dynamic>)));
    allProjects
      ..clear()
      ..addAll((j['projects'] as List).map((e) => Project.fromJson(e as Map<String, dynamic>)));
    allInvoices
      ..clear()
      ..addAll((j['invoices'] as List).map((e) => Invoice.fromJson(e as Map<String, dynamic>)));
    Client.all
      ..clear()
      ..addAll(((j['clients'] ?? []) as List).map((e) => Client.fromJson(e as Map<String, dynamic>)));
    allExpenses
      ..clear()
      ..addAll(((j['expenses'] ?? []) as List).map((e) => Expense.fromJson(e as Map<String, dynamic>)));
    allDocs
      ..clear()
      ..addAll(((j['docs'] ?? []) as List).map((e) => DocItem.fromJson(e as Map<String, dynamic>)));
    final st = (j['settings'] ?? {}) as Map<String, dynamic>;
    calSync = (st['cs'] ?? false) as bool;
    look = 'neo';
    kNeo = true;
    appLock = (st['alk'] ?? false) as bool;
    lockAfterSec = ((st['lka'] ?? 30) as num).toInt();
    voiceAuto = (st['va'] ?? true) as bool;
    haptics = (st['hap'] ?? true) as bool;
    autoBackup = (st['auto'] ?? true) as bool;
    lang = (st['lang'] ?? lang) as String;
    notifMorning = (st['nm'] ?? true) as bool;
    notifMorningMin = (st['nmm'] ?? 540) as int;
    notifEvening = (st['ne'] ?? true) as bool;
    notifEveningMin = (st['nem'] ?? 1200) as int;
    notifTasks = (st['nt'] ?? true) as bool;
    notifInvoices = (st['ni'] ?? true) as bool;
    notifLate = (st['nl'] ?? true) as bool;
    voiceLocale = (st['vl'] ?? 'auto') as String;
    voiceEngine = (st['ve'] ?? 'whisper') as String;
    notifAsked = (st['na'] ?? false) as bool;
    themeMode = (st['thm'] ?? 'light') as String;
    neoMode = (st['nmd'] ?? 'dark') as String;
    final wpv = ((st['wp'] ?? 0) as num).toInt();
    wallpaper = (wpv >= 1 && wpv <= kBgCount) ? wpv : 0;
    kWallpaper.value = wallpaper;
    themeIdx = ((st['th'] ?? -1) as num).toInt();
    darkFromMin = (st['dfm'] ?? 1140) as int;
    darkToMin = (st['dtm'] ?? 360) as int;
    // older data kept these settings globally: copy them into every space that has none of its own
    final rawSpaces = j['spaces'] as List;
    for (int i = 0; i < spaces.length && i < rawSpaces.length; i++) {
      final raw = rawSpaces[i] as Map<String, dynamic>;
      if (!raw.containsKey('cur') && st['cur'] != null) spaces[i].currency = st['cur'] as String;
      if (!raw.containsKey('due') && st['due'] != null) spaces[i].dueDays = st['due'] as int;
      if (!raw.containsKey('al') && st['alerts'] != null) spaces[i].alerts = st['alerts'] as bool;
    }
  }

  void _migrateClients() {
    for (final p in allProjects) {
      if (p.clientId.isEmpty && p.legacyClient.trim().isNotEmpty) {
        Client? found;
        for (final c in Client.all) {
          if (c.name.toLowerCase() == p.legacyClient.trim().toLowerCase()) found = c;
        }
        found ??= _addClientRaw(p.legacyClient.trim(), phone: p.legacyPhone, city: p.legacyCity);
        p.clientId = found.id;
      }
      p.legacyClient = '';
    }
  }

  Client _addClientRaw(String name, {String email = '', String phone = '', String city = ''}) {
    final c = Client(id: _id(), name: name, email: email, phone: phone, city: city);
    Client.all.add(c);
    return c;
  }

  void _ensureSpace() {
    if (spaces.isEmpty) {
      final s = Space(_id(), 'MY WORKSPACE', profile.name.toUpperCase(), 0);
      spaces.add(s);
      currentSpace = s.id;
    }
    if (!spaces.any((s) => s.id == currentSpace)) currentSpace = spaces.first.id;
    _applyTheme();
  }

  void _applyTheme() {
    final sp = spaces.firstWhere((s) => s.id == currentSpace, orElse: () => spaces.first);
    if (themeIdx < 0) themeIdx = sp.colorIdx; // first run after the update: keep the look it had
    C.apply(kPalettes[themeIdx % kPalettes.length]);
    kCurrency = sp.currency;
    kHaptics = haptics;
    kLang = lang;
  }

  Space get space => spaces.firstWhere((s) => s.id == currentSpace, orElse: () => spaces.first);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      groqKey = p.getString('sabaar_groq') ?? '';
      final raw = p.getString(_key);
      if (raw != null) _fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final b = p.getString(_bKey);
      if (b != null) {
        backups
          ..clear()
          ..addAll((jsonDecode(b) as List).map((e) => BackupInfo.fromJson(e as Map<String, dynamic>)));
      }
    } catch (_) {}
    await Rates.loadCached();
    refreshRates();
    _migrateClients();
    _ensureSpace();
    purgeOldTrash(notify: false);
    final autos = backups.where((b) => b.auto).toList();
    final stale = autos.isEmpty || DateTime.now().difference(autos.first.at).inDays >= 7;
    if (autoBackup && stale && (allProjects.isNotEmpty || allInvoices.isNotEmpty)) {
      createBackup(auto: true, notify: false);
    }
    _loaded = true;
    _lastDark = isDarkNow;
    _applyDark(_lastDark);
    _themeTimer?.cancel();
    _themeTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkDark());
    await _save();
  }

  void setTab(int i) {
    tab = i;
    notifyListeners();
  }

  // ---------- queries (always scoped to the current space) ----------
  List<Project> get projects => allProjects.where((p) => p.spaceId == currentSpace && !p.trashed).toList();
  List<Project> get trash => allProjects.where((p) => p.spaceId == currentSpace && p.trashed).toList();
  List<Invoice> get _spaceDocs => allInvoices.where((i) {
        if (i.spaceId != currentSpace) return false;
        final p = project(i.projectId);
        return p == null || !p.trashed;
      }).toList();
  /// real invoices of this space (quotes are kept apart)
  List<Invoice> get invoices => _spaceDocs.where((i) => !i.quote).toList();
  List<Invoice> get quotes => _spaceDocs.where((i) => i.quote).toList()..sort((a, b) => a.due.compareTo(b.due));

  Project? project(String id) {
    for (final p in allProjects) {
      if (p.id == id) return p;
    }
    return null;
  }

  Invoice? invoice(String id) {
    for (final i in allInvoices) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<Project> byStatus(PStatus s) => projects.where((p) => p.status == s).toList();
  List<Invoice> invoicesOf(String pid) => allInvoices.where((i) => i.projectId == pid).toList();
  List<Invoice> get unpaid => invoices.where((i) => !i.paid).toList();
  List<Invoice> get paid => invoices.where((i) => i.paid).toList();
  int pendingOf(String pid) => allInvoices.where((i) => i.projectId == pid && !i.quote && !i.paid).length;

  /// every task of the active and finished projects in this space (on-hold projects are left out)
  List<TaskRef> get allTasks {
    final out = <TaskRef>[];
    for (final p in projects) {
      if (p.status == PStatus.hold) continue; // paused projects show no tasks until they are active again
      for (final t in p.tasks) {
        out.add(TaskRef(p, t));
      }
    }
    return out;
  }

  List<TaskRef> get _open => allTasks.where((r) => !r.t.done).toList();
  List<TaskRef> get tasksToday => _open.where((r) => dayOf(r.t.due) == today).toList();
  List<TaskRef> get tasksUpcoming =>
      _open.where((r) => dayOf(r.t.due).isAfter(today)).toList()..sort((a, b) => a.t.due.compareTo(b.t.due));
  List<TaskRef> get tasksOverdue =>
      _open.where((r) => dayOf(r.t.due).isBefore(today)).toList()..sort((a, b) => a.t.due.compareTo(b.t.due));

  List<Invoice> get overdue =>
      unpaid.where((i) => !dayOf(i.due).isAfter(today)).toList()..sort((a, b) => a.due.compareTo(b.due));

  double get overdueTotal => overdue.fold(0.0, (a, i) => a + i.balance);
  /// Estimated total of unpaid invoices, converted into the space currency.
  double get unpaidTotal => unpaid.fold(0.0, (a, i) => a + (Rates.convert(i.balance, i.cur, kCurrency) ?? 0));
  bool get unpaidEstimated => unpaid.any((i) => i.cur != kCurrency);
  /// Invoices that could not be converted yet (no rates downloaded so far).
  int get unpaidOther => unpaid.where((i) => Rates.convert(i.balance, i.cur, kCurrency) == null).length;

  Future<void> refreshRates({bool force = false}) async {
    if (await Rates.refresh(force: force)) notifyListeners();
  }

  int get nextInvoiceNo => allInvoices.where((i) => i.spaceId == currentSpace && !i.quote).fold<int>(0, (a, i) => math.max(a, i.number)) + 1;
  int get nextQuoteNo => allInvoices.where((i) => i.spaceId == currentSpace && i.quote).fold<int>(0, (a, i) => math.max(a, i.number)) + 1;

  // ---------- clients ----------
  List<Client> get clients => Client.all;

  Client addClient(String name, {String email = '', String phone = '', String city = ''}) {
    final c = _addClientRaw(name, email: email, phone: phone, city: city);
    notifyListeners();
    return c;
  }

  void deleteClient(String id) {
    Client.all.removeWhere((c) => c.id == id);
    for (final p in allProjects) {
      if (p.clientId == id) p.clientId = '';
    }
    notifyListeners();
  }

  int projectsOfClient(String id) => projects.where((p) => p.clientId == id).length;

  // ---------- projects & tasks ----------
  Project newProject() {
    final p = Project(
      id: _id(),
      spaceId: currentSpace,
      name: 'New Project',
      due: today.add(const Duration(days: 7)),
      tasks: [Task(id: _id(), name: 'New Task', due: today.add(const Duration(days: 1)))],
    );
    allProjects.insert(0, p);
    notifyListeners();
    return p;
  }

  /// Moves the project to the trash. It is deleted for good after [kTrashDays] days.
  void deleteProject(String id) {
    final p = project(id);
    if (p == null) return;
    p.deletedAt = DateTime.now();
    notifyListeners();
  }

  void restoreProject(Project p) {
    p.deletedAt = null;
    notifyListeners();
  }

  void purgeProject(Project p) {
    allProjects.remove(p);
    allInvoices.removeWhere((i) => i.projectId == p.id);
    notifyListeners();
  }

  void emptyTrash() {
    final t = trash;
    for (final p in t) {
      allProjects.remove(p);
      allInvoices.removeWhere((i) => i.projectId == p.id);
    }
    notifyListeners();
  }

  void purgeOldTrash({bool notify = true}) {
    final old = allProjects.where((p) => p.trashed && DateTime.now().difference(p.deletedAt!).inDays >= kTrashDays).toList();
    for (final p in old) {
      allProjects.remove(p);
      allInvoices.removeWhere((i) => i.projectId == p.id);
    }
    if (old.isNotEmpty && notify) notifyListeners();
  }

  int daysLeft(Project p) {
    final used = DateTime.now().difference(p.deletedAt ?? DateTime.now()).inDays;
    final left = kTrashDays - used;
    return left < 0 ? 0 : left;
  }

  // ---------- hourly billing and task timers ----------
  void setHourlyOn(Project p, bool on) {
    p.hrOn = on;
    notifyListeners();
  }

  ({Project p, Task t})? get runningTimer {
    for (final p in allProjects) {
      if (p.trashed) continue;
      for (final t in p.tasks) {
        if (t.running) return (p: p, t: t);
      }
    }
    return null;
  }

  /// Counts the time of [t]. Only one timer runs at a time: starting another stops the first.
  void startTimer(Project p, Task t) {
    final cur = runningTimer;
    if (cur != null && cur.t != t) finishTimer(cur.p, cur.t);
    t.timerStart ??= DateTime.now();
    notifyListeners();
  }

  /// Stops the timer and prices the task by the hour when the project is billed hourly.
  void finishTimer(Project p, Task t) {
    final st = t.timerStart;
    if (st == null) return;
    final nowT = DateTime.now();
    t.spentMs += nowT.difference(st).inMilliseconds;
    t.log.add([st.millisecondsSinceEpoch, nowT.millisecondsSinceEpoch]);
    t.timerStart = null;
    applyHourly(p, t);
    notifyListeners();
  }

  void applyHourly(Project p, Task t) {
    if (!p.hrOn || p.hrRate <= 0 || t.spentMs <= 0) return;
    t.price = double.parse((t.spentMs / 3600000 * p.hrRate).toStringAsFixed(2));
    t.currency = p.hrCur;
    if (p.retOn) t.extra = true;
  }

  void resetTimer(Project p, Task t) {
    t.timerStart = null;
    t.spentMs = 0;
    notifyListeners();
  }

  // ---------- monthly retainers ----------
  static String _ym(int y, int m) => '$y-${m.toString().padLeft(2, '0')}';

  void setRetainerOn(Project p, bool on) {
    p.retOn = on;
    notifyListeners();
  }

  /// Invoice of a retainer project: the monthly fee (once per month) plus the finished paid extras.
  Invoice? _newRetainerInvoice(Project p) {
    final t0 = today;
    final key = _ym(t0.year, t0.month);
    final billed = allInvoices.any((i) => i.projectId == p.id && i.lines.any((l) => l.retKey == key));
    final cur = p.retCurrency;
    final extras = p.tasks.where((t) => t.extra && t.done && !t.invoiced && t.cur == cur).toList();
    final withFee = !billed && p.retAmount > 0;
    if (!withFee && extras.isEmpty) return null;
    final label = '${monthFull[t0.month - 1]} ${t0.year}';
    final lines = <Line>[
      if (withFee) Line(kLang == 'ar' ? 'اتفاق شهري – $label' : 'MONTHLY RETAINER – ${label.toUpperCase()}', 1, p.retAmount, retKey: key),
    ];
    for (final t in extras) {
      t.invoiced = true;
      lines.add(Line(t.name.toUpperCase(), 1, t.price, taskId: t.id));
    }
    final inv = Invoice(
      id: _id(),
      number: nextInvoiceNo,
      projectId: p.id,
      spaceId: p.spaceId,
      due: t0.add(Duration(days: dueDays)),
      currency: cur,
      lines: lines,
      notes: profile.terms,
    );
    allInvoices.add(inv);
    notifyListeners();
    return inv;
  }

  Task addTask(Project p) {
    final t = Task(id: _id(), name: 'New Task', due: today.add(const Duration(days: 1)));
    p.tasks.add(t);
    _syncStatus(p);
    notifyListeners();
    return t;
  }

  void deleteTask(Project p, Task t) {
    p.tasks.remove(t);
    _syncStatus(p);
    notifyListeners();
  }

  void toggleTask(Project p, Task t) {
    t.done = !t.done;
    if (t.done && t.running) finishTimer(p, t);
    t.doneAt = t.done ? DateTime.now() : null;
    if (t.done && t.repeat.isNotEmpty && !t.spawned) {
      t.spawned = true;
      final i = p.tasks.indexOf(t);
      p.tasks.insert(
        i + 1,
        Task(
          id: _id(),
          name: t.name,
          due: nextRepeat(t.due, t.repeat),
          prio: t.prio,
          desc: t.desc,
          price: t.price,
          currency: t.currency,
          extra: t.extra,
          timeMin: t.timeMin,
          repeat: t.repeat,
        ),
      );
    }
    _syncStatus(p);
    notifyListeners();
  }

  /// The due date of the next copy of a repeating task (never earlier than tomorrow).
  static DateTime nextRepeat(DateTime d, String rule) {
    var n = dayOf(d);
    final floor = dayOf(DateTime.now()).add(const Duration(days: 1));
    do {
      if (rule == 'daily') {
        n = DateTime(n.year, n.month, n.day + 1);
      } else if (rule == 'weekly') {
        n = DateTime(n.year, n.month, n.day + 7);
      } else {
        final tm = DateTime(n.year, n.month + 1, 1);
        n = DateTime(tm.year, tm.month, math.min(d.day, DateUtils.getDaysInMonth(tm.year, tm.month)));
      }
    } while (n.isBefore(floor));
    return n;
  }

  void _syncStatus(Project p) {
    if (p.tasks.isNotEmpty && p.tasks.every((t) => t.done)) {
      p.status = PStatus.done;
    } else if (p.status == PStatus.done) {
      p.status = PStatus.active;
    }
  }

  void toggleHold(Project p) {
    p.status = p.status == PStatus.active ? PStatus.hold : PStatus.active;
    notifyListeners();
  }

  // ---------- invoices ----------
  /// Builds an invoice from every finished task that has not been invoiced yet.
  /// Returns null when there is nothing to invoice.
  Invoice? newInvoice(Project p) {
    if (p.retOn) return _newRetainerInvoice(p);
    // nothing left to invoice at all
    if (!p.tasks.any((t) => !t.invoiced)) return null;
    // finished tasks go on the invoice by default; unfinished ones can be added while editing
    final all = p.tasks.where((t) => t.done && !t.invoiced).toList();
    // one invoice has one currency: tasks in other currencies wait for the next invoice
    final cur = all.isEmpty || all.any((t) => t.cur == kCurrency) ? kCurrency : all.first.cur;
    final ready = all.where((t) => t.cur == cur).toList();
    for (final t in ready) {
      t.invoiced = true;
    }
    final inv = Invoice(
      id: _id(),
      number: nextInvoiceNo,
      projectId: p.id,
      spaceId: p.spaceId,
      due: today.add(Duration(days: dueDays)),
      currency: cur,
      lines: ready.map((t) => Line(t.name.toUpperCase(), 1, t.price, taskId: t.id)).toList(),
      notes: profile.terms,
    );
    allInvoices.add(inv);
    notifyListeners();
    return inv;
  }

  /// Tasks of the invoice's project that are not on any invoice yet (finished first).
  List<Task> invoiceable(Invoice inv) {
    final p = project(inv.projectId);
    if (p == null) return [];
    final onIt = inv.lines.map((l) => l.taskId).whereType<String>().toSet();
    final l = p.tasks.where((t) => !t.invoiced && !onIt.contains(t.id) && (!p.retOn || t.extra)).toList();
    l.sort((a, b) => (a.done == b.done) ? 0 : (a.done ? -1 : 1));
    return l;
  }

  /// Task price expressed in the invoice's currency (converted at today's rate when they differ).
  double priceIn(Task t, Invoice inv) {
    if (inv.lines.isEmpty || t.cur == inv.cur) return t.price;
    final v = Rates.convert(t.price, t.cur, inv.cur);
    return v == null ? t.price : (v * 100).round() / 100;
  }

  void addTaskToInvoice(Invoice inv, Task t) {
    if (t.invoiced && !inv.quote) return;
    if (inv.lines.isEmpty) inv.currency = t.currency;
    if (!inv.quote) t.invoiced = true;
    final hrs = t.spentMs / 3600000;
    final label = hrs > 0 ? '${t.name.toUpperCase()}  ·  ${hrs.toStringAsFixed(2)} H' : t.name.toUpperCase();
    inv.lines.add(Line(label, 1, priceIn(t, inv), taskId: t.id));
    notifyListeners();
  }

  void addCustomLine(Invoice inv) {
    inv.lines.add(Line('', 1, 0));
    notifyListeners();
  }

  void removeInvoiceLine(Invoice inv, Line l) {
    final id = l.taskId;
    final p = project(inv.projectId);
    if (id != null && p != null && !inv.quote) {
      final t = p.task(id);
      if (t != null) t.invoiced = false;
    }
    inv.lines.remove(l);
    notifyListeners();
  }

  void deleteInvoice(Invoice inv) {
    final p = project(inv.projectId);
    if (p != null && !inv.quote) {
      for (final l in inv.lines) {
        final id = l.taskId;
        if (id == null) continue;
        final t = p.task(id);
        if (t != null) t.invoiced = false;
      }
    }
    allInvoices.remove(inv);
    notifyListeners();
  }

  /// Marks the invoice fully paid (adds a payment for what is left) or clears every payment.
  void setPaid(Invoice i, bool v) {
    if (v) {
      if (i.balance > 0.004) i.payments.add(Payment(i.balance, DateTime.now()));
    } else {
      i.payments.clear();
    }
    notifyListeners();
  }

  void addPayment(Invoice i, double amount, DateTime at) {
    if (amount <= 0) return;
    i.payments.add(Payment(amount, at));
    i.payments.sort((a, b) => a.at.compareTo(b.at));
    notifyListeners();
  }

  void removePayment(Invoice i, Payment p) {
    i.payments.remove(p);
    notifyListeners();
  }

  /// A price offer built from the project's priced tasks. Nothing is marked as invoiced.
  Invoice newQuote(Project p) {
    final tasks = p.tasks.where((t) => !t.invoiced && t.price > 0 && (!p.retOn || t.extra)).toList();
    final cur = tasks.isEmpty || tasks.any((t) => t.cur == kCurrency) ? kCurrency : tasks.first.cur;
    final lines = <Line>[
      if (p.retOn && p.retAmount > 0) Line(kLang == 'ar' ? 'اتفاق شهري' : 'MONTHLY RETAINER', 1, p.retAmount),
      for (final t in tasks.where((t) => t.cur == cur)) Line(t.name.toUpperCase(), 1, t.price, taskId: t.id),
    ];
    if (lines.isEmpty) lines.add(Line('', 1, 0));
    final q = Invoice(
      id: _id(),
      number: nextQuoteNo,
      projectId: p.id,
      spaceId: p.spaceId,
      due: today.add(const Duration(days: 14)),
      currency: p.retOn && p.retAmount > 0 && tasks.isEmpty ? p.retCurrency : cur,
      lines: lines,
      notes: profile.terms,
      quote: true,
    );
    allInvoices.add(q);
    notifyListeners();
    return q;
  }

  /// The client accepted the quote: it becomes a real invoice with the next invoice number.
  void convertQuote(Invoice q) {
    final p = project(q.projectId);
    q.number = nextInvoiceNo;
    q.quote = false;
    q.due = today.add(Duration(days: dueDays));
    if (p != null) {
      for (final l in q.lines) {
        final id = l.taskId;
        final t = id == null ? null : p.task(id);
        if (t != null) t.invoiced = true;
      }
    }
    notifyListeners();
  }

  // ---------- helpers used by the voice assistant ----------
  /// Re-checks whether a project is active or finished after its tasks changed.
  void refreshStatus(Project p) {
    _syncStatus(p);
    notifyListeners();
  }

  Task makeTask(Project p, {required String name, DateTime? due, double price = 0, String cur = '', Prio prio = Prio.normal, int? timeMin}) {
    final t = Task(id: _id(), name: name, due: due ?? today.add(const Duration(days: 1)), price: price, currency: cur == kCurrency ? '' : cur, prio: prio, timeMin: timeMin);
    p.tasks.add(t);
    _syncStatus(p);
    notifyListeners();
    return t;
  }

  /// An invoice or quote built from lines the user dictated.
  Invoice makeInvoice(Project p, {required bool quote, required List<Line> lines, String? currency, DateTime? due}) {
    final inv = Invoice(
      id: _id(),
      number: quote ? nextQuoteNo : nextInvoiceNo,
      projectId: p.id,
      spaceId: p.spaceId,
      due: due ?? today.add(Duration(days: quote ? 14 : dueDays)),
      currency: (currency == null || currency == kCurrency) ? '' : currency,
      lines: lines,
      notes: profile.terms,
      quote: quote,
    );
    allInvoices.add(inv);
    notifyListeners();
    return inv;
  }

  // ---------- spaces ----------
  Space addSpace(String name, int colorIdx) {
    final cur = spaces.isEmpty ? null : space;
    final s = Space(_id(), name.toUpperCase(), profile.name.toUpperCase(), colorIdx,
        currency: cur?.currency ?? 'EGP', dueDays: cur?.dueDays ?? 14, alerts: cur?.alerts ?? true);
    spaces.add(s);
    notifyListeners();
    return s;
  }

  void switchSpace(String id) {
    currentSpace = id;
    filterDay = null;
    tab = 0;
    _applyTheme();
    notifyListeners();
  }

  void setTheme(int idx) {
    themeIdx = idx % kPalettes.length;
    _applyTheme();
    notifyListeners();
    rebuildAll();
  }

  void renameSpace(Space sp, String name) {
    sp.name = name.toUpperCase();
    notifyListeners();
  }

  /// Returns false when it is the last remaining space.
  bool deleteSpace(Space sp) {
    if (spaces.length <= 1) return false;
    allProjects.removeWhere((p) => p.spaceId == sp.id);
    allInvoices.removeWhere((i) => i.spaceId == sp.id);
    spaces.remove(sp);
    if (currentSpace == sp.id) {
      currentSpace = spaces.first.id;
      filterDay = null;
    }
    _applyTheme();
    notifyListeners();
    return true;
  }

  // ---------- settings ----------
  void setCurrency(String c) {
    space.currency = c;
    kCurrency = c;
    notifyListeners();
  }

  void setDueDays(int d) {
    space.dueDays = d;
    notifyListeners();
  }

  Future<void> askNotifications() async {
    if (notifAsked) return;
    notifAsked = true;
    notifyListeners();
    await Notifier.requestPermission();
  }

  void setNotif({bool? morning, int? morningMin, bool? evening, int? eveningMin, bool? tasks, bool? invoices, bool? late}) {
    if (morning != null) notifMorning = morning;
    if (morningMin != null) notifMorningMin = morningMin;
    if (evening != null) notifEvening = evening;
    if (eveningMin != null) notifEveningMin = eveningMin;
    if (tasks != null) notifTasks = tasks;
    if (invoices != null) notifInvoices = invoices;
    if (late != null) notifLate = late;
    if (morning == true || evening == true || tasks == true || invoices == true || late == true) Notifier.requestPermission();
    notifyListeners();
  }

  void setHaptics(bool v) {
    haptics = v;
    kHaptics = v;
    notifyListeners();
  }

  void setLang(String l) {
    lang = l;
    kLang = l;
    notifyListeners();
  }

  void setAutoBackup(bool v) {
    autoBackup = v;
    notifyListeners();
  }

  void setAlerts(bool v) {
    space.alerts = v;
    notifyListeners();
  }

  void setFilterDay(DateTime? d) {
    filterDay = d;
    notifyListeners();
  }

  void wipeSpace() {
    allProjects.removeWhere((p) => p.spaceId == currentSpace);
    allInvoices.removeWhere((i) => i.spaceId == currentSpace);
    notifyListeners();
  }

  void wipeAll() {
    allProjects.clear();
    allInvoices.clear();
    allExpenses.clear();
    allDocs.clear();
    Client.all.clear();
    backups.clear();
    spaces.clear();
    profile = Profile('', '', '');
    haptics = true;
    autoBackup = true;
    filterDay = null;
    tab = 0;
    _ensureSpace();
    notifyListeners();
  }

  // ---------- v4: settings ----------

  void setCalSync(bool v) {
    calSync = v;
    notifyListeners();
  }

  void setAppLock(bool v) {
    appLock = v;
    notifyListeners();
  }

  void setLockAfter(int sec) {
    lockAfterSec = sec;
    notifyListeners();
  }

  void setVoiceAuto(bool v) {
    voiceAuto = v;
    notifyListeners();
  }

  // ---------- v4: expenses ----------
  List<Expense> expensesOf(String projectId) => allExpenses.where((e) => e.projectId == projectId).toList()..sort((a, b) => b.date.compareTo(a.date));

  Expense addExpense({String projectId = '', required String name, required double amount, String currency = '', DateTime? date, String category = ''}) {
    final e = Expense(id: _id(), projectId: projectId, name: name, amount: amount, currency: currency == kCurrency ? '' : currency, date: date ?? DateTime.now(), category: category);
    allExpenses.insert(0, e);
    notifyListeners();
    return e;
  }

  void deleteExpense(Expense e) {
    allExpenses.remove(e);
    notifyListeners();
  }

  // ---------- v4: revisions ----------
  void addRevision(Project p, [int by = 1]) {
    p.revUsed = (p.revUsed + by).clamp(0, 999);
    notifyListeners();
  }

  void setRevisionsAllowed(Project p, int n) {
    p.revAllowed = n.clamp(0, 99);
    notifyListeners();
  }

  // ---------- v4: files and links ----------
  void addLink(Project p, ProjLink l) {
    p.links.add(l);
    notifyListeners();
  }

  void removeLink(Project p, ProjLink l) {
    p.links.remove(l);
    notifyListeners();
  }

  // ---------- v4: proposals and contracts ----------
  List<DocItem> docsOf(String projectId, {String? kind}) =>
      allDocs.where((d) => d.projectId == projectId && (kind == null || d.kind == kind)).toList()..sort((a, b) => b.at.compareTo(a.at));

  DocItem addDoc(DocItem d) {
    allDocs.insert(0, d);
    notifyListeners();
    return d;
  }

  void deleteDoc(DocItem d) {
    allDocs.remove(d);
    notifyListeners();
  }

  String newId() => _id();

  // ---------- backups ----------
  BackupInfo createBackup({bool auto = false, bool notify = true}) {
    final b = BackupInfo(
      id: _id(),
      at: DateTime.now(),
      auto: auto,
      projects: allProjects.where((p) => !p.trashed).length,
      tasks: allProjects.fold<int>(0, (a, p) => a + p.tasks.length),
      invoices: allInvoices.length,
      clients: Client.all.length,
      data: jsonEncode(_toJson()),
    );
    backups.insert(0, b);
    final autos = backups.where((e) => e.auto).toList();
    if (autos.length > 5) {
      for (final o in autos.skip(5)) {
        backups.remove(o);
      }
    }
    if (notify) notifyListeners();
    return b;
  }

  void deleteBackup(BackupInfo b) {
    backups.remove(b);
    notifyListeners();
  }

  /// Everything as one JSON text (the Groq key stays on the phone and is not included).
  String exportData() => jsonEncode({'app': 'sabaar', 'v': 4, 'at': DateTime.now().millisecondsSinceEpoch, 'data': _toJson()});

  /// Replaces the current data with a backup file's text. Returns false when it is not a Sabaar backup.
  bool importData(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      final d = (j['app'] == 'sabaar' ? j['data'] : j) as Map<String, dynamic>;
      if (d['projects'] == null || d['profile'] == null) return false;
      createBackup(notify: false);
      _fromJson(d);
      _migrateClients();
      _ensureSpace();
      filterDay = null;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  void restoreBackup(BackupInfo b) {
    _fromJson(jsonDecode(b.data) as Map<String, dynamic>);
    _migrateClients();
    _ensureSpace();
    filterDay = null;
    notifyListeners();
  }
}
