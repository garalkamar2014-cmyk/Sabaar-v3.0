import 'nudges.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai_panel.dart';
import 'bot_head.dart';
import 'neo_bot.dart';
import 'led_text.dart';
import 'l10n.dart';
import 'models.dart';
import 'theme.dart';

/// The assistant character that lives on top of every screen.
/// Tap: opens the Personal Assistant. Drag / throw it anywhere. Long-press: it dances.
/// Its eyes follow your finger, it reacts to tasks, payments and timers, and when you leave it alone
/// it stays where it is and hovers. When it has not been used for a while it shrinks into a glowing dot,
/// and it comes back with a pop when it has something to say (or when you tap the dot).
class FloatingMascot extends StatefulWidget {
  const FloatingMascot({super.key});
  @override
  State<FloatingMascot> createState() => _FloatingMascotState();
}

class _FloatingMascotState extends State<FloatingMascot> with TickerProviderStateMixin, WidgetsBindingObserver {
  static const double _size = 92;
  static const _key = 'sabaar_mascot';
  final brain = BotBrain.i;
  final ctrl = BotController();
  final rnd = math.Random();

  double fx = 1, fy = 1;
  bool dragging = false, walking = false;
  BotMood? temp;
  Timer? tempTimer, bubbleTimer, tick;
  String? bubble;
  LedText? led;
  DateTime? ledStart;
  Offset look = Offset.zero;
  Duration moveDur = Duration.zero;
  Size area = Size.zero;
  EdgeInsets pad = EdgeInsets.zero;

  // throwing
  late final Ticker phys;
  Offset vel = Offset.zero; // fraction per second
  Duration lastPhys = Duration.zero;
  final List<double> shakes = [];
  DateTime nextStroll = DateTime.now().add(const Duration(seconds: 30));
  bool yawned = false;
  // presence: 1 = here, 0 = gone (it shrinks into a faint glowing dot when it has not been used for a while)
  late final AnimationController pres = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 800));
  bool appearing = true, hidden = false;
  DateTime lastUse = DateTime.now();
  AppState? _s;
  bool _hasLate = false;
  DateTime nextAuto = DateTime.now().add(const Duration(seconds: 14));
  // messages are rare: it mostly just shows expressions, and speaks only after you have been in the app a while
  DateTime nextTip = DateTime.now().add(const Duration(minutes: 12));
  DateTime nextWorry = DateTime.now().add(const Duration(minutes: 6));
  DateTime nextEmote = DateTime.now().add(const Duration(seconds: 25));
  int tipIx = 0;

  // what happened in the app last time (to notice changes)
  int? sDone, sTasks, sPays, sProjects;
  bool? sTimer;
  bool greeted = false;

  @override
  void initState() {
    super.initState();
    brain.addListener(_onBrain);
    WidgetsBinding.instance.addObserver(this);
    phys = createTicker(_physStep);
    _load();
    tick = Timer.periodic(const Duration(milliseconds: 140), (_) => _think());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final t in _readTimers) {
      t.cancel();
    }
    brain.removeListener(_onBrain);
    phys.dispose();
    pres.dispose();
    tick?.cancel();
    tempTimer?.cancel();
    bubbleTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && brain.enabled && !brain.aiOpen) {
      brain.lastTouch = DateTime.now();
      yawned = false;
      ctrl.play(BotAction.wave);
      _react(BotMood.happy, ms: 1800);
      nextAuto = DateTime.now().add(const Duration(seconds: 20));
    }
  }

  void _onBrain() {
    if (brain.aiOpen) lastUse = DateTime.now();
    if (brain.screenSeq != seenScreenSeq) {
      seenScreenSeq = brain.screenSeq;
      final n = brain.screen;
    }
    if (mounted) setState(() {});
  }

  int seenScreenSeq = 0;
  int? lastTab;
  DateTime lastComment = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<String, int> _jokeIx = {};

  // (English, Arabic) funny lines per screen
  static const Map<String, List<(String, String)>> _jokes = {
    'tab0': [
      ('Facts only. No excuses.', 'حقائق بس. من غير أعذار.'),
      ('Hello, future-you!', 'أهلاً يا نفسي في المستقبل!'),
      ('Coffee first. Maybe.', 'القهوة الأول. يمكن.'),
    ],
    'tab1': [
      ('So much beautiful work!', 'شغل حلو أوي!'),
      ('Finish one first!', 'إخلص واحد الأول!'),
      ('Tiny piles of adventure.', 'أكوام مغامرات صغيرة.'),
    ],
    'tab2': [
      ('My favorite paperwork!', 'ورقي المفضل!'),
      ('Money talk. I did not hear.', 'كلام فلوس. مسمعتش.'),
      ('Done is not paid.', 'الشغل خلص مش يعني اتدفع.'),
    ],
    'project': [
      ('Quiet. Promise.', 'هسكت. وعد.'),
      ('Pick one. Crush it.', 'اختار واحدة وإفرمها.'),
      ('I smell a deadline.', 'ريحة ديدلاين.'),
    ],
    'settings': [
      ('Tiny switches, big changes.', 'أزرار صغيرة، تغييرات كبيرة.'),
      ('Nothing red. Maybe.', 'متلمسش الأحمر. يمكن.'),
    ],
    'profile': [
      ('Looking sharp, boss!', 'شكلك شيك يا مدير!'),
      ('Add your CV!', 'ضيف سيرتك الذاتية!'),
    ],
    'reports': [
      ('I love charts!', 'بحب الرسومات!'),
      ('Is that growth? Wow.', 'ده نمو؟ يا سلام.'),
    ],
    'spaces': [
      ('Rooms for your work.', 'أوض لشغلك.'),
      ('Which space today?', 'أنهي مساحة النهارده؟'),
    ],
    'search': [
      ('Type it. I will cheer.', 'اكتب وأنا هشجعك.'),
      ('Lost something?', 'ضيعت حاجة؟'),
    ],
    'backup': [
      ('Smart. Back it up!', 'ذكي. احفظ نسخة!'),
      ('Computers love to betray.', 'الأجهزة بتحب تخون.'),
    ],
    'trash': [
      ('Rescue time!', 'وقت الإنقاذ!'),
      ('Projects dream here.', 'المشاريع بتحلم هنا.'),
    ],
    'clients': [
      ('They pay my snacks!', 'دول بيدفعوا سناكسي!'),
      ('Be nice. They pay.', 'كن لطيف. هما بيدفعوا.'),
    ],
    'page': [
      ('A new page!', 'صفحة جديدة!'),
      ('I am coming too!', 'أنا جاي معاك!'),
    ],
  };

  void _comment(String name) {
    if (!mounted || !brain.enabled || brain.aiOpen || dragging || hidden || !appearing) return;
    final now = DateTime.now();
    if (now.difference(lastComment).inSeconds < 4) return;
    final list = _jokes[name] ?? _jokes['page']!;
    final i = _jokeIx[name] ?? rnd.nextInt(list.length);
    _jokeIx[name] = (i + 1) % list.length;
    lastComment = now;
    for (final t in _readTimers) {
      t.cancel();
    }
    _readTimers.clear();
    const acts = [BotAction.giggle, BotAction.wink, BotAction.nod, BotAction.think, BotAction.wave, BotAction.dance];
    ctrl.play(acts[rnd.nextInt(acts.length)]);
    final line = list[i];
    _say(kLang == 'ar' ? line.$2 : line.$1, seconds: 5);
    nextAuto = now.add(const Duration(seconds: 15));
    nextTip = now.add(const Duration(seconds: 40));
  }

  Future<void> _load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final v = sp.getString(_key);
      if (v != null) {
        final p = v.split(',');
        if (p.length == 2 && mounted) {
          setState(() {
            fx = (double.tryParse(p[0]) ?? 1).clamp(0.0, 1.0).toDouble();
            fy = (double.tryParse(p[1]) ?? 1).clamp(0.0, 1.0).toDouble();
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, '${fx.toStringAsFixed(4)},${fy.toStringAsFixed(4)}');
    } catch (_) {}
  }

  // ---------- geometry ----------
  double get _minX => 6;
  double get _maxX => math.max(_minX + 1, area.width - _size - 6);
  double get _minY => pad.top + 26;
  double get _maxY => math.max(_minY + 1, area.height - _size - (92 + pad.bottom));
  Offset get _pos => Offset(_minX + fx * (_maxX - _minX), _minY + fy * (_maxY - _minY));
  Offset get _center => _pos + const Offset(_size / 2, _size / 2);

  // ---------- thinking (looks, idle life) ----------
  void _think() {
    if (!mounted || area == Size.zero || !brain.enabled || brain.aiOpen) return;
    final idleFor = DateTime.now().difference(brain.lastTouch);
    // eyes follow the last touch for a few seconds
    var nl = Offset.zero;
    if (brain.hasPointer && idleFor.inSeconds < 6 && !dragging) {
      final d = brain.pointer - _center;
      nl = Offset((d.dx / 160).clamp(-1.0, 1.0).toDouble(), (d.dy / 160).clamp(-1.0, 1.0).toDouble());
    }
    var changed = false;
    if ((nl - look).distance > 0.06) {
      look = nl;
      changed = true;
    }
    final now = DateTime.now();
    if (hidden) {
      // it only comes back for something worth saying
      if (now.isAfter(nextTip)) {
        nextTip = now.add(Duration(minutes: 14 + rnd.nextInt(10)));
        _tip();
      } else if (_hasLate && now.isAfter(nextWorry)) {
        nextWorry = now.add(Duration(minutes: 40 + rnd.nextInt(20)));
        _readLate();
      }
    } else if (!dragging && temp == null && bubble == null) {
      if (_asleep) {
        // sleeping: nothing happens until you touch the screen
      } else if (now.isAfter(nextTip)) {
        _tip();
        nextTip = now.add(Duration(minutes: 14 + rnd.nextInt(10)));
      } else if (_hasLate && now.isAfter(nextWorry)) {
        _readLate();
        nextWorry = now.add(Duration(minutes: 40 + rnd.nextInt(20)));
      } else if (now.isAfter(nextEmote)) {
        // a small, natural expression now and then instead of words
        nextEmote = now.add(Duration(seconds: 30 + rnd.nextInt(50)));
        const pool = [BotMood.happy, BotMood.thinking, BotMood.sparkle, BotMood.shy, BotMood.happy, BotMood.joy];
        _react(pool[rnd.nextInt(pool.length)], ms: 1600 + rnd.nextInt(1200));
        if (rnd.nextInt(3) == 0) ctrl.play(rnd.nextBool() ? BotAction.wink : BotAction.nod);
      }
    }
    // no touching or using for 50 s: a yawn; at 60 s: it falls asleep until the next touch
    final last = brain.lastTouch.isAfter(lastUse) ? brain.lastTouch : lastUse;
    final idle = now.difference(last).inSeconds;
    if (idle < 2) yawned = false;
    if (idle >= 50 && !yawned && !hidden && !dragging && bubble == null) {
      yawned = true;
      ctrl.play(BotAction.yawn);
    }
    final asleep = idle >= 60 && !dragging;
    if (_asleep && !asleep && !hidden) {
      ctrl.play(BotAction.nod);
      _react(BotMood.surprised, ms: 900);
    }
    if (changed || asleep != _asleep) {
      _asleep = asleep;
      setState(() {});
    }
  }

  bool _asleep = false;

  void _hide() {
    if (hidden || !appearing) return;
    appearing = false;
    _react(BotMood.sleepy, ms: 900);
    pres.duration = const Duration(milliseconds: 900);
    pres.animateTo(0, curve: Curves.linear).whenComplete(() {
      if (mounted && !appearing) setState(() => hidden = true);
    });
    setState(() {});
  }

  void _appear() {
    lastUse = DateTime.now();
    if (appearing && !hidden) return;
    appearing = true;
    hidden = false;
    pres.duration = const Duration(milliseconds: 750);
    pres.animateTo(1, curve: Curves.linear);
    setState(() {});
    ctrl.play(BotAction.giggle);
  }

  // ---------- reactions ----------
  void _say(String? text, {int seconds = 4}) {
    bubbleTimer?.cancel();
    if (text == null) return;
    if (hidden || !appearing) {
      _appear();
      bubbleTimer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) _say(text, seconds: seconds);
      });
      return;
    }
    lastUse = DateTime.now();
    // the message scrolls over the face like an LED sign
    LedText.make(tr(text)).then((l) {
      if (!mounted || l == null) return;
      bubbleTimer?.cancel();
      lastUse = DateTime.now();
      setState(() {
        bubble = text;
        led = l;
        ledStart = DateTime.now();
      });
      bubbleTimer = Timer(Duration(milliseconds: (l.seconds * 1000).round() + 500), () {
        if (mounted) {
          setState(() {
            bubble = null;
            led = null;
          });
        }
      });
    });
  }

  void _react(BotMood m, {int ms = 1400}) {
    tempTimer?.cancel();
    setState(() => temp = m);
    tempTimer = Timer(Duration(milliseconds: ms), () {
      if (mounted) setState(() => temp = null);
    });
  }

  double _talk() => bubble == null ? 0 : (0.35 + 0.4 * math.sin(DateTime.now().millisecondsSinceEpoch / 70.0)).abs().clamp(0.0, 1.0).toDouble();

  String? _timerText() {
    final r = _s?.runningTimer;
    if (r == null) return null;
    final sec = r.t.elapsedMs ~/ 1000;
    String two(int n) => n.toString().padLeft(2, '0');
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  final List<Timer> _readTimers = [];

  /// Reads the late work out loud: first the count, then each late invoice, then the late tasks.
  void _readLate() {
    final s = _s;
    if (s == null) return;
    for (final t in _readTimers) {
      t.cancel();
    }
    _readTimers.clear();
    final ar = kLang == 'ar';
    final lines = <String>[];
    final inv = s.overdue;
    if (inv.isNotEmpty) {
      lines.add('Late invoices: ${inv.length}');
      for (final i in inv.take(3)) {
        final pr = s.project(i.projectId);
        final who = (pr == null) ? '' : (pr.client.isNotEmpty ? pr.client : pr.name);
        final days = s.today.difference(dayOf(i.due)).inDays;
        final amount = '${money(i.balance)} ${i.cur}';
        lines.add(ar
            ? '$who · $amount · متأخرة $days يوم'
            : '$who · $amount · ${days}d late');
      }
      if (inv.length > 3) lines.add(ar ? 'و ${inv.length - 3} فواتير أخرى' : '+ ${inv.length - 3} more invoices');
    }
    final late = s.projects.expand((p) => p.tasks.map((t) => (p: p, t: t))).where((e) => !e.t.done && dayOf(e.t.due).isBefore(s.today)).toList();
    if (late.isNotEmpty) {
      lines.add('Late tasks: ${late.length}');
      for (final e in late.take(2)) {
        lines.add('${e.t.name} · ${e.p.name}');
      }
    }
    if (lines.isEmpty) return;
    _react(lines.length >= 3 ? BotMood.angry : BotMood.worried, ms: 5200 * lines.length + 600);
    var delay = 0;
    for (final l in lines) {
      _readTimers.add(Timer(Duration(milliseconds: delay), () {
        if (mounted) _say(l, seconds: 4);
      }));
      delay += 5200;
    }
  }

  void _tip() {
    final s = _s;
    if (s == null) return;
    final todays = s.projects.expand((p) => p.tasks).where((t) => !t.done && dayOf(t.due) == s.today).length;
    final lateInv = s.overdue.length;
    final tips = <String>[
      'Tap to talk',
      'Drag me!',
      if (!kNeo) 'Long-press: dance',
      if (todays > 0) 'Due today: $todays',
      if (lateInv > 0) 'Late invoices: $lateInv',
      'Throw me!',
    ];
    const funny = <(String, String)>[
      ('Drink water. I cannot.', 'اشرب مياه. أنا مقدرش.'),
      ('Tasks do not finish themselves.', 'المهام مبتخلصش لوحدها.'),
      ('Stretch your back!', 'مد ضهرك!'),
      ('Deadlines get angrier.', 'الديدلاين بيزعل أكتر.'),
      ('Invoices do not send themselves.', 'الفواتير مبتتبعتش لوحدها.'),
      ('Stay sharp. Bloom late.', 'خليك حاد. وازدهر متأخر.'),
      ('I am Sabaar Jr.!', 'أنا صبّار الصغير!'),
      ('Where are the snacks?', 'فين السناكس؟'),
    ];
    final nd = Nudges.compute(s);
    if (nd.isNotEmpty && tipIx % 3 == 1) {
      final n = nd[rnd.nextInt(nd.length)];
      tipIx++;
      ctrl.play(BotAction.none);
      _say(n.text, seconds: 6);
      return;
    }
    if (tipIx % 3 == 2) {
      final f = funny[rnd.nextInt(funny.length)];
      tipIx++;
      ctrl.play(BotAction.giggle);
      _say(kLang == 'ar' ? f.$2 : f.$1, seconds: 5);
      return;
    }
    final tip = tips[tipIx++ % tips.length];
    ctrl.play(tip.startsWith('Late') ? BotAction.none : BotAction.wave);
    _say(tip, seconds: 5);
  }

  void _noticeApp(AppState s) {
    final tasks = s.allProjects.where((p) => !p.trashed).expand((p) => p.tasks).toList();
    final done = tasks.where((t) => t.done).length;
    final pays = s.invoices.fold<int>(0, (a, i) => a + i.payments.length);
    final projects = s.allProjects.where((p) => !p.trashed).length;
    final timer = s.runningTimer != null;
    lastTab = s.tab;
    if (sDone != null) {
      if (done > sDone! || pays > sPays! || projects > sProjects!) {
        if (hidden || !appearing) _appear();
      }
      if (done > sDone!) {
        ctrl.play(BotAction.celebrate);
        _react(BotMood.joy, ms: 2200);
      } else if (pays > sPays!) {
        _react(BotMood.money, ms: 3000);
      } else if (projects > sProjects!) {
        ctrl.play(BotAction.celebrate);
        _react(BotMood.sparkle, ms: 2600);
      } else if (tasks.length > sTasks!) {
        ctrl.play(BotAction.nod);
      } else if (tasks.length < sTasks! || projects < sProjects!) {
        ctrl.play(BotAction.shake);
      }
    }
    sDone = done;
    sTasks = tasks.length;
    sPays = pays;
    sProjects = projects;
    sTimer = timer;
  }

  void _greet(AppState s) {
    if (greeted) return;
    greeted = true;
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      final h = DateTime.now().hour;
      final first = s.profile.name.trim().split(RegExp(r'\s+')).first;
      final base = h < 12 ? 'Good morning' : (h < 18 ? 'Good afternoon' : 'Good evening');
      ctrl.play(BotAction.giggle);
      _react(BotMood.happy, ms: 1800);
    });
  }

  BotMood _moodFor(AppState s) {
    if (_asleep) return BotMood.sleepy;
    if (s.runningTimer != null) return BotMood.focused;
    final h = DateTime.now().hour;
    final todays = s.projects.expand((p) => p.tasks).where((t) => dayOf(t.due) == s.today).toList();
    if (todays.isNotEmpty && todays.every((t) => t.done)) return BotMood.happy;
    if (h >= 23 || h < 6) return BotMood.sleepy;
    return BotMood.idle;
  }

  // ---------- throwing ----------
  void _physStep(Duration el) {
    final dt = ((el - lastPhys).inMicroseconds / 1e6).clamp(0.0, 0.05).toDouble();
    lastPhys = el;
    var nfx = fx + vel.dx * dt, nfy = fy + vel.dy * dt;
    var v = vel;
    if (nfx < 0 || nfx > 1) {
      v = Offset(-v.dx * 0.6, v.dy);
      nfx = nfx.clamp(0.0, 1.0).toDouble();
    }
    if (nfy < 0 || nfy > 1) {
      v = Offset(v.dx, -v.dy * 0.6);
      nfy = nfy.clamp(0.0, 1.0).toDouble();
    }
    final f = math.pow(0.04, dt).toDouble(); // friction
    v = v * f;
    setState(() {
      fx = nfx;
      fy = nfy;
      vel = v;
    });
    if (v.distance < 0.05) {
      phys.stop();
      _save();
    }
  }

  void _shakeCheck(double dx) {
    shakes.add(dx);
    if (shakes.length > 14) shakes.removeAt(0);
    var flips = 0;
    for (int i = 1; i < shakes.length; i++) {
      if (shakes[i] * shakes[i - 1] < 0 && shakes[i].abs() > 2) flips++;
    }
    if (flips >= 6 && temp != BotMood.dizzy) {
      shakes.clear();
      _react(BotMood.dizzy, ms: 2600);
    }
  }

  void _openAssistant() {
    final ctx = navKey.currentContext;
    if (ctx != null) showAiAssistant(ctx);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!brain.enabled || brain.aiOpen) return const SizedBox.shrink();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _noticeApp(s);
      _greet(s);
    });
    _s = s;
    _hasLate = s.overdue.isNotEmpty || s.projects.any((p) => p.tasks.any((t) => !t.done && dayOf(t.due).isBefore(s.today)));
    final base = _moodFor(s);
    final mood = dragging ? BotMood.surprised : (temp ?? base);
    final mq = MediaQuery.of(context);
    pad = mq.padding;
    final Widget head = kNeo
        ? NeoBotHead(led: led, ledStart: ledStart, size: _size, presence: pres, appearing: appearing, mood: mood, look: look, controller: ctrl, timerOf: _timerText, talkOf: _talk)
        : SizedBox(
            width: _size,
            height: _size,
            child: Stack(alignment: Alignment.center, children: [
              AnimatedBuilder(
                animation: pres,
                builder: (_, child) {
                  final pc = pres.value.clamp(0.0, 1.0).toDouble();
                  final k = appearing ? Curves.easeOutBack.transform(pc) : Curves.easeInOutCubic.transform(pc);
                  return Opacity(opacity: (pc / 0.35).clamp(0.0, 1.0).toDouble(), child: Transform.scale(scale: 0.06 + 0.94 * k, child: child));
                },
                child: undark(BotHead(led: led, ledStart: ledStart, size: _size, mood: mood, look: look, dragging: dragging, walking: false, calm: true, controller: ctrl, timerOf: _timerText, talkOf: _talk)),
              ),
              PresenceDot(presence: pres, color: const Color(0xFF59D8B0)),
            ]),
          );
    return LayoutBuilder(builder: (context, c) {
      area = Size(c.maxWidth, c.maxHeight);
      final pos = _pos;
      final onRight = fx > 0.5;
      final dur = dragging || phys.isActive ? Duration.zero : moveDur;
      return Stack(clipBehavior: Clip.none, children: [
        AnimatedPositioned(
          duration: dur,
          curve: Curves.easeInOut,
          left: pos.dx,
          top: pos.dy,
          width: _size,
          height: _size,
          child: IgnorePointer(
            ignoring: hidden,
            child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              lastUse = DateTime.now();
              HapticFeedback.selectionClick();
              _react(BotMood.happy, ms: 700);
              Future.delayed(const Duration(milliseconds: 420), () {
                if (mounted) _openAssistant();
              });
            },
            onLongPress: () {
              lastUse = DateTime.now();
              HapticFeedback.mediumImpact();
              ctrl.play(BotAction.dance);
            },
            onPanStart: (_) {
              lastUse = DateTime.now();
              phys.stop();
              vel = Offset.zero;
              HapticFeedback.lightImpact();
              setState(() => dragging = true);
            },
            onPanUpdate: (d) {
              _shakeCheck(d.delta.dx);
              setState(() {
                fx = ((pos.dx + d.delta.dx - _minX) / (_maxX - _minX)).clamp(0.0, 1.0).toDouble();
                fy = ((pos.dy + d.delta.dy - _minY) / (_maxY - _minY)).clamp(0.0, 1.0).toDouble();
                look = Offset((d.delta.dx / 6).clamp(-1.0, 1.0).toDouble(), (d.delta.dy / 6).clamp(-1.0, 1.0).toDouble());
              });
            },
            onPanEnd: (d) {
              lastUse = DateTime.now();
              setState(() {
                dragging = false;
                look = Offset.zero;
              });
              final v = Offset(d.velocity.pixelsPerSecond.dx / (_maxX - _minX), d.velocity.pixelsPerSecond.dy / (_maxY - _minY));
              if (v.distance > 0.8) {
                vel = v * 0.9;
                lastPhys = Duration.zero;
                phys.start();
                ctrl.play(BotAction.spin);
              } else {
                _react(BotMood.happy, ms: 900);
                _save();
              }
            },
            child: AnimatedScale(
              scale: dragging ? 1.12 : 1,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              child: head,
            ),
          ),
          ),
        ),
        if (hidden)
          Positioned(
            left: pos.dx + _size / 2 - 26,
            top: pos.dy + _size / 2 - 26,
            width: 52,
            height: 52,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                _appear();
              },
            ),
          ),
      ]);
    });
  }
}
