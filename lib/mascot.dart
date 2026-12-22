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
  DateTime nextTip = DateTime.now().add(const Duration(seconds: 50));
  DateTime nextWorry = DateTime.now().add(const Duration(seconds: 20));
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
      _say('Welcome back!');
      nextAuto = DateTime.now().add(const Duration(seconds: 20));
    }
  }

  void _onBrain() {
    if (brain.aiOpen) lastUse = DateTime.now();
    if (brain.screenSeq != seenScreenSeq) {
      seenScreenSeq = brain.screenSeq;
      final n = brain.screen;
      if (n != null) Future.delayed(const Duration(milliseconds: 650), () => _comment(n));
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
      ('Ah, the Today screen. Facts only, no excuses.', 'شاشة النهارده. حقائق بس، من غير أعذار.'),
      ('Let us see what future-you left for today-you.', 'نشوق بقا اللي انت سايبه من امبارح.'),
      ('Today: where good intentions meet deadlines.', 'النهارده: حيث تقابل النوايا الحسنة الديدلاين.'),
      ('Coffee first, tasks second. Maybe.', 'القهوة الأول، الشغل بعدين. يمكن.'),
    ],
    'tab1': [
      ('Projects! Look at all this beautiful work.', 'المشاريع! بص كل الشغل الحلو ده.'),
      ('So many projects. Is any of them yours? Kidding.', 'مشاريع كتير أوي. أنا بهزر طبعاً.'),
      ('Each of these is a tiny pile of adventures.', 'كل مشروع هنا كوم مغامرات صغير.'),
      ('Pssst. Finish one before starting another!', 'إخلص واحد قبل ما تبدأ في التاني!'),
    ],
    'tab2': [
      ('Invoices! My favorite kind of paperwork.', 'الفواتير! نوعي المفضل من الورق.'),
      ('Money talk. I will pretend not to listen.', 'كلام فلوس. هعمل نفسي مش سامع.'),
      ('Remember: work done is not money received.', 'افتكر: الشغل اللي خلص مش هو الفلوس اللي وصلت.'),
      ('Chasing late payers? I will bring the cape.', 'بتجري ورا المتأخرين؟ أنا هجيب الكاب.'),
    ],
    'project': [
      ('Peeking into a project. I will be quiet. Promise.', 'بدخل مشروع. هسكت. وعد.'),
      ('Tasks everywhere! Pick one and crush it.', 'مهام في كل حتة! اختار واحدة وإفرمها.'),
      ('Is that a deadline I smell?', 'هو ده ريحة ديدلاين؟'),
      ('Add hours, add tasks, add snacks.', 'ضيف ساعات، ضيف مهام، ضيف سناكس.'),
    ],
    'settings': [
      ('Settings. Where tiny switches make big changes.', 'الإعدادات. حيث أزرار صغيرة تعمل تغييرات كبيرة.'),
      ('Do not touch anything red. Kidding. Maybe.', 'متلمسش حاجة حمرا. بهزر. يمكن.'),
      ('Try the new colors! I look great in all of them.', 'جرب الألوان! أنا حلو في كلهم.'),
    ],
    'profile': [
      ('Your profile. Looking sharp, Creative Director!', 'ملفك الشخصي. شكلك شيك يا مدير!'),
      ('Upload your CV. Future clients will thank you.', 'ارفع السيرة الذاتية. عملاء المستقبل هيشكروك.'),
      ('Is this your good side? It is all good.', 'ده أحسن جانب ليك؟ كله حلو.'),
    ],
    'reports': [
      ('Charts! I love charts. Look at them go.', 'رسومات! بحب الرسومات. بصلها وهي بتتحرك.'),
      ('Numbers do not lie. They just exaggerate sometimes.', 'الأرقام مبتكدبش. بس أحياناً بتبالغ.'),
      ('Is that a growth curve I see? Be still my heart.', 'ده منحنى نمو؟ قلبي يا ناس.'),
    ],
    'spaces': [
      ('Spaces. Like rooms for your work.', 'المساحات. زي أوض لشغلك.'),
      ('Which space today? Choose wisely.', 'أنهي مساحة النهارده؟ اختار بحكمة.'),
    ],
    'search': [
      ('Lost something? I am great at finding things. Not.', 'ضيعت حاجة؟ أنا شاطر في اللقى. مش أوي.'),
      ('Type it, I will pretend I helped.', 'اكتب وأنا هعمل إني ساعدت.'),
    ],
    'backup': [
      ('Backups! Smart. Future-you says thank you.', 'نسخ احتياطي! ذكي. نفسك في المستقبل بتشكرك.'),
      ('Save your work. Computers love to betray.', 'احفظ شغلك. الأجهزة بتحب تخون.'),
    ],
    'trash': [
      ('The trash. Where projects go to dream.', 'سلة المحذوفات. حيث تحلم المشاريع.'),
      ('Everything here can still be saved. Rescue time!', 'كل حاجة هنا ممكن تتنقذ. وقت الإنقاذ!'),
    ],
    'clients': [
      ('Clients! The people who pay for my snacks.', 'العملاء! الناس اللي بتدفع تمن سناكسي.'),
      ('Be nice to clients. They sign the invoices.', 'كن لطيف مع العملاء. هما اللي بيدفعوا.'),
    ],
    'page': [
      ('Ooh, a new page. What is in here?', 'أوه، صفحة جديدة. إيه اللي جواها؟'),
      ('Exploring? I am coming with you!', 'بتستكشف؟ أنا جاي معاك!'),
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
        nextTip = now.add(Duration(seconds: 100 + rnd.nextInt(80)));
        _tip();
      } else if (_hasLate && now.isAfter(nextWorry)) {
        nextWorry = now.add(Duration(seconds: 180 + rnd.nextInt(100)));
        _readLate();
      }
    } else if (!dragging && temp == null && bubble == null) {
      if (now.difference(lastUse).inSeconds >= 50) {
        _hide();
      } else if (now.isAfter(nextTip)) {
        _tip();
        nextTip = now.add(Duration(seconds: 100 + rnd.nextInt(80)));
      } else if (_hasLate && now.isAfter(nextWorry)) {
        _readLate();
        nextWorry = now.add(Duration(seconds: 180 + rnd.nextInt(100)));
      }
    }
    const asleep = false;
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
    setState(() => bubble = text);
    bubbleTimer = Timer(Duration(seconds: seconds), () {
      if (mounted) setState(() => bubble = null);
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
            ? 'فاتورة ${i.code} · $who · $amount · متأخرة منذ ${arCount(days, 'يوم', 'يومين', 'أيام', 'يوماً')}'
            : 'Invoice ${i.code} · $who · $amount · $days ${days == 1 ? 'day' : 'days'} late');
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
    _react(lines.length >= 3 ? BotMood.angry : BotMood.worried, ms: 3600 * lines.length + 600);
    var delay = 0;
    for (final l in lines) {
      _readTimers.add(Timer(Duration(milliseconds: delay), () {
        if (mounted) _say(l, seconds: 4);
      }));
      delay += 3600;
    }
  }

  void _tip() {
    final s = _s;
    if (s == null) return;
    final todays = s.projects.expand((p) => p.tasks).where((t) => !t.done && dayOf(t.due) == s.today).length;
    final lateInv = s.overdue.length;
    final tips = <String>[
      'Tap me to talk',
      'Drag me anywhere',
      if (!kNeo) 'Long-press to see me dance',
      if (todays > 0) 'Tasks due today: $todays',
      if (lateInv > 0) 'Late invoices: $lateInv',
      'Throw me across the screen!',
    ];
    const funny = <(String, String)>[
      ('Drink some water. I cannot, I am a robot.', 'اشرب مياه. أنا مقدرش، أنا روبوت.'),
      ('Fun fact: tasks do not finish themselves.', 'معلومة: المهام مبتخلصش لوحدها.'),
      ('Stretch your back. I will wait. I have time.', 'مد ضهرك. هستنى. معايا وقت.'),
      ('I work for cables and good vibes.', 'أنا بشتغل بالكابلات والطاقة الإيجابية.'),
      ('If you ignore the deadline, it gets angrier.', 'لو تجاهلت الديدلاين بيزعل أكتر.'),
      ('Plot twist: the invoice will not send itself.', 'مفاجأة: الفاتورة مش هتتبعت لوحدها.'),
      ('Cactus tip: stay sharp, drink little, bloom late.', 'نصيحة صبار: خليك حاد، واشرب قليل، وازدهر متأخر.'),
      ('My name is Sabaar Jr. Nice to meet you!', 'اسمي صبّار الصغير. تشرفت بيك!'),
      ('I was told there would be snacks.', 'قالولي هيكون في سناكس.'),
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
    if (lastTab != null && lastTab != s.tab) _comment('tab${s.tab}');
    lastTab = s.tab;
    if (sDone != null) {
      if (done > sDone!) {
        ctrl.play(BotAction.celebrate);
        _react(BotMood.joy, ms: 2200);
        _say('Nice work!');
      } else if (pays > sPays!) {
        _react(BotMood.money, ms: 3000);
        _say('Payment received!');
      } else if (projects > sProjects!) {
        ctrl.play(BotAction.celebrate);
        _react(BotMood.sparkle, ms: 2600);
        _say('New project!');
      } else if (tasks.length > sTasks!) {
        ctrl.play(BotAction.nod);
        _say('New task added');
      } else if (tasks.length < sTasks! || projects < sProjects!) {
        ctrl.play(BotAction.shake);
        _say('Removed');
      } else if (timer && sTimer == false) {
        _say('Timer is running');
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
      _say(first.isEmpty ? base : '$base $first', seconds: 5);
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
      _say('Whoa, I am dizzy!');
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
        ? NeoBotHead(size: _size, presence: pres, appearing: appearing, mood: mood, look: look, controller: ctrl, timerOf: _timerText, talkOf: _talk)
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
                child: undark(BotHead(size: _size, mood: mood, look: look, dragging: dragging, walking: false, calm: true, controller: ctrl, timerOf: _timerText, talkOf: _talk)),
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
        if (bubble != null)
          AnimatedPositioned(
            duration: dur,
            curve: Curves.easeInOut,
            left: onRight ? null : pos.dx + _size * 0.75,
            right: onRight ? (c.maxWidth - pos.dx - _size * 0.25) : null,
            top: pos.dy - 4,
            child: IgnorePointer(
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  constraints: BoxConstraints(maxWidth: c.maxWidth * 0.62),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                  decoration: BoxDecoration(
                    color: C.cream,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [BoxShadow(color: C.sh(34), blurRadius: 12, offset: const Offset(0, 4))],
                  ),
                  child: Text(bubble!, style: inter(11, w: FontWeight.w700, color: C.ink)),
                ),
              ),
            ),
          ),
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
              if (!kNeo) _say('Let us dance!');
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
