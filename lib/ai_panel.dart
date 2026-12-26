import 'dart:async';
import 'dart:io' show Directory;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'ai_actions.dart';
import 'messages.dart';
import 'nudges.dart';
import 'ai_service.dart';
import 'dialogs.dart';
import 'l10n.dart';
import 'models.dart';
import 'screens/documents_page.dart' show importDocFlow;
import 'screens/project_screen.dart';
import 'bot_head.dart';
import 'account.dart';
import 'ai_gateway.dart';
import 'config.dart';
import 'neo_bot.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens the AI assistant full screen. When it creates a project, that project is opened.
Future<void> showAiAssistant(BuildContext context) async {
  if (BotBrain.i.aiOpen) return;
  BotBrain.i.setAiOpen(true);
  final id = await Navigator.of(context).push<String>(PageRouteBuilder<String>(
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, __, ___) => const _AiPage(),
    transitionsBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: c,
        child: ScaleTransition(scale: Tween<double>(begin: 1.04, end: 1).animate(c), child: child),
      );
    },
  ));
  BotBrain.i.setAiOpen(false);
  if (id != null && context.mounted) {
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => ProjectScreen(id: id)));
  }
}

const _dialects = <String, String>{
  'auto': 'AUTO',
  'ar-EG': 'EGYPTIAN',
  'ar-SA': 'SAUDI',
  'ar-AE': 'EMIRATI',
  'en-US': 'ENGLISH',
};

class _AiPage extends StatefulWidget {
  const _AiPage();
  @override
  State<_AiPage> createState() => _AiPageState();
}

class _AiPageState extends State<_AiPage> with SingleTickerProviderStateMixin {
  final txt = TextEditingController();
  final focus = FocusNode();
  final stt = SpeechToText();
  final rec = AudioRecorder();
  StreamSubscription<Amplitude>? _amp;
  bool ready = false;
  bool listening = false; // phone recognizer running
  bool recording = false; // clip being recorded for Whisper
  bool transcribing = false;
  bool busy = false;
  String err = '';
  String base = '';
  AiCommand? plan;
  List<String>? applied; // results after the plan was carried out

  // animation state
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier(0);
  Duration _last = Duration.zero;
  double t = 0; // seconds
  double phase = 0; // orb rotation (cycles)
  double energy = 0.2; // 0..1, smoothed
  double level = 0; // microphone level 0..1

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((el) {
      final dt = ((el - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
      _last = el;
      t = el.inMicroseconds / 1e6;
      final target = busy || transcribing ? 0.85 : ((listening || recording) ? 0.45 + 0.55 * level : 0.2);
      energy += (target - energy) * math.min(1.0, dt * 4);
      phase += dt * (0.05 + energy * 0.32);
      _frame.value++;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _amp?.cancel();
    stt.cancel();
    rec.dispose();
    txt.dispose();
    focus.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- voice
  bool _whisper(AppState s) => !kIsWeb;
  DateTime _recStart = DateTime.now();
  DateTime _lastVoice = DateTime.now();
  bool _heard = false;

  Future<String?> _locale(AppState s) async {
    final want = s.voiceLocale == 'auto' ? (kLang == 'ar' ? 'ar-EG' : 'en-US') : s.voiceLocale;
    try {
      final list = await stt.locales();
      for (final l in list) {
        if (l.localeId.replaceAll('_', '-').toLowerCase() == want.toLowerCase()) return l.localeId;
      }
      if (want.startsWith('ar')) {
        for (final l in list) {
          if (l.localeId.toLowerCase().startsWith('ar')) return l.localeId;
        }
      }
    } catch (_) {}
    return null;
  }

  void _setText(String t) {
    txt.text = base.isEmpty ? t : '$base $t';
    txt.selection = TextSelection.collapsed(offset: txt.text.length);
  }

  Future<void> _toggleWhisper(AppState s) async {
    if (transcribing) return;
    if (recording) {
      String? path;
      _amp?.cancel();
      level = 0;
      try {
        path = await rec.stop();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        recording = false;
        transcribing = true;
      });
      try {
        if (path == null) throw AiException('No audio was recorded.');
        final r = await AiService.transcribe(path, s);
        if (mounted) setState(() => _setText(r));
        if (mounted && s.voiceAuto && txt.text.trim().isNotEmpty) {
          setState(() => transcribing = false);
          return _send(s);
        }
      } on AiException catch (e) {
        if (mounted) setState(() => err = e.message);
      } catch (_) {
        if (mounted) setState(() => err = 'Something went wrong. Check your internet and try again.');
      }
      if (mounted) setState(() => transcribing = false);
      return;
    }
    try {
      if (!await rec.hasPermission()) {
        setState(() => err = 'Allow the microphone for Sabaar in the phone settings.');
        return;
      }
      base = txt.text.trim();
      await rec.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 16000, numChannels: 1),
        path: '${Directory.systemTemp.path}/sabaar_voice.m4a',
      );
      _recStart = DateTime.now();
      _lastVoice = _recStart;
      _heard = false;
      _amp = rec.onAmplitudeChanged(const Duration(milliseconds: 90)).listen((a) {
        level = ((a.current + 45) / 45).clamp(0.0, 1.0);
        final now = DateTime.now();
        if (level > 0.3) {
          _heard = true;
          _lastVoice = now;
        }
        if (!recording) return;
        final quiet = now.difference(_lastVoice).inMilliseconds;
        final total = now.difference(_recStart).inSeconds;
        if (s.voiceAuto && ((_heard && quiet > 2200) || (!_heard && total > 12) || total > 90)) {
          _toggleWhisper(s);
        }
      });
      HapticFeedback.lightImpact();
      setState(() {
        recording = true;
        err = '';
      });
    } catch (e) {
      setState(() => err = 'Could not start the microphone ($e)');
    }
  }

  Future<void> _toggle(AppState s) async {
    focus.unfocus();
    if (!Gateway.ready(s)) {
      setState(() => err = AppConfig.hosted ? 'Sign in with Google in Settings to use the assistant.' : 'Add your Groq key in Settings first.');
      return;
    }
    if (_whisper(s)) return _toggleWhisper(s);
    if (listening) {
      await stt.stop();
      if (mounted) setState(() => listening = false);
      return;
    }
    if (!ready) {
      ready = await stt.initialize(
        onStatus: (st) {
          if (mounted && (st == 'done' || st == 'notListening')) {
            setState(() {
              if (listening && txt.text.trim() == base) err = 'I did not hear anything. Try again, or switch the voice engine in Settings.';
              listening = false;
              level = 0;
            });
          }
        },
        onError: (e) {
          if (mounted) {
            setState(() {
              listening = false;
              err = 'Voice error: ${e.errorMsg}';
            });
          }
        },
      );
      if (!ready) {
        if (mounted) setState(() => err = 'Voice input is not available. Allow the microphone and make sure the Google app is installed.');
        return;
      }
    }
    final loc = await _locale(s);
    base = txt.text.trim();
    HapticFeedback.lightImpact();
    setState(() {
      listening = true;
      err = '';
    });
    await stt.listen(
      onResult: (r) {
        if (mounted) setState(() => _setText(r.recognizedWords));
      },
      onSoundLevelChange: (l) => level = ((l + 2) / 12).clamp(0.0, 1.0),
      localeId: loc,
      listenFor: const Duration(seconds: 90),
      pauseFor: const Duration(seconds: 6),
    );
  }

  bool _looksLikeDoc(String q) {
    if (q.length < 400 || '\n'.allMatches(q).length < 6) return false;
    final head = q.substring(0, q.length < 240 ? q.length : 240).toLowerCase();
    final words = head.contains('عرض') || head.contains('عقد') || head.contains('اتفاق') || head.contains('proposal') || head.contains('contract') || head.contains('agreement');
    final numbered = RegExp(r'^\s*[0-9٠-٩]{1,2}[.)]\s+\S', multiLine: true).allMatches(q).length >= 2;
    return words || numbered;
  }

  Future<void> _send(AppState s) async {
    if (busy || transcribing) return;
    if (listening) await stt.stop();
    if (recording) await _toggleWhisper(s);
    focus.unfocus();
    final q = txt.text.trim();
    if (q.isEmpty) return;
    // a whole proposal or contract pasted in: split it into titled sections instead of sending it to the AI
    if (_looksLikeDoc(q)) {
      final done = await importDocFlow(context, text: q);
      if (done && mounted) setState(() => txt.clear());
      return;
    }
    setState(() {
      busy = true;
      err = '';
      listening = false;
    });
    try {
      final r = await AiService.command(q, s);
      if (mounted) setState(() => plan = r);
    } on AiException catch (e) {
      if (mounted) setState(() => err = e.message);
    } catch (_) {
      if (mounted) setState(() => err = 'Something went wrong. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  // ---------------------------------------------------------------- pieces
  Widget _glass({required Widget child, double radius = 28, EdgeInsetsGeometry? padding, double fill = 0.10}) => kNeo
      ? Container(
          padding: padding,
          decoration: BoxDecoration(color: const Color(0xFF1F1F23), borderRadius: BorderRadius.circular(radius)),
          child: child,
        )
      : ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(fill),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: Colors.white.withOpacity(0.22)),
            ),
            child: child,
          ),
        ),
      );

  final bot = BotController();

  BotMood get _botMood {
    if (err.isNotEmpty) return err.startsWith('I did not hear') ? BotMood.confused : BotMood.sad;
    if (busy || transcribing) return BotMood.thinking;
    if (listening || recording) return BotMood.listening;
    if (applied != null && applied!.isNotEmpty) return BotMood.sparkle;
    return BotMood.idle;
  }

  double _talk() {
    if (listening || recording) return level.clamp(0.0, 1.0).toDouble();
    if (busy) return (0.35 + 0.35 * math.sin(t * 13)).clamp(0.0, 1.0).toDouble();
    return 0;
  }

  final AlwaysStoppedAnimation<double> _here = const AlwaysStoppedAnimation(1);

  Widget _orb(double size) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => bot.play(BotAction.giggle),
        onLongPress: () => bot.play(BotAction.wink),
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(alignment: Alignment.center, children: [
            Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _BlobPainter(this, _frame)))),
            NeoBotHead(size: size * 0.84, presence: _here, mood: _botMood, controller: bot, talkOf: _talk),
          ]),
        ),
      );

  Widget _bars() => SizedBox(
        width: 64,
        height: 30,
        child: CustomPaint(painter: _BarsPainter(this, _frame)),
      );

  Widget _chip(String text, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: _glass(
          radius: 14,
          fill: 0.08,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(text, style: inter(9.5, w: FontWeight.w700, color: Colors.white.withOpacity(0.85))),
        ),
      );

  Widget _pill(AppState s) {
    final active = listening || recording;
    final hasText = txt.text.trim().isNotEmpty;
    return _glass(
      radius: 32,
      fill: 0.13,
      padding: EdgeInsetsDirectional.fromSTEB(22, kNeo ? 8 : 6, kNeo ? 8 : 8, kNeo ? 8 : 6),
      child: Row(children: [
        Expanded(
          child: active || transcribing
              ? Row(children: [
                  if (active) _bars(),
                  if (active) const SizedBox(width: 12),
                  Flexible(
                    child: Text(transcribing ? 'Writing it down ...' : (s.voiceAuto ? 'Listening ... I stop when you pause' : 'Listening ... tap to stop'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(14, color: Colors.white.withOpacity(0.85))),
                  ),
                ])
              : TextField(
                  controller: txt,
                  focusNode: focus,
                  minLines: 1,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  style: inter(15, color: Colors.white),
                  cursorColor: Colors.white,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 16),
                    hintText: tr('Ask anything...'),
                    hintStyle: inter(15, color: Colors.white.withOpacity(0.55)),
                  ),
                ),
        ),
        if (!transcribing)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggle(s),
            child: Container(
              width: 46,
              height: 46,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(shape: BoxShape.circle, color: active ? (kNeo ? const Color(0xFFFF8A7A) : C.red) : (kNeo ? const Color(0xFFD8FF2A) : Colors.transparent)),
              child: Icon(active ? Icons.stop_rounded : Icons.graphic_eq_rounded, size: 24, color: kNeo ? const Color(0xFF15161A) : Colors.white),
            ),
          ),
        if (hasText && !active && !transcribing)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _send(s),
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(shape: BoxShape.circle, color: C.limeBright),
              child: busy
                  ? Padding(padding: const EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2.2, color: C.navy))
                  : Icon(Icons.arrow_upward_rounded, size: 22, color: C.navy),
            ),
          ),
      ]),
    );
  }

  Widget _actionCard(AiAction a) {
    final accent = a.skip ? const Color(0xFFFFB4A8) : (a.danger ? const Color(0xFFFF9C94) : C.limeBright);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _glass(
        radius: 24,
        fill: 0.09,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Pill(a.badge, bg: accent, fg: C.navy, size: 9, hPad: 12),
          const SizedBox(height: 9),
          Text(a.title, style: inter(17, w: FontWeight.w700, color: Colors.white)),
          for (final l in a.lines)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(l, style: inter(12.5, w: FontWeight.w400, color: Colors.white.withOpacity(0.82))),
            ),
          if (a.warn != null)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(a.warn!, style: inter(11.5, w: FontWeight.w600, color: const Color(0xFFFFC9A8))),
            ),
        ]),
      ),
    );
  }

  Widget _bottomButtons({required Widget left, required Widget right}) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
        child: Row(children: [Expanded(child: left), const SizedBox(width: 10), Expanded(flex: 2, child: right)]),
      );

  Widget _backBtn() => GestureDetector(
        onTap: () => setState(() => plan = null),
        child: _glass(radius: 26, padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('BACK', style: inter(12, w: FontWeight.w700, color: Colors.white)))),
      );

  Widget _review(AppState s, AiCommand p) {
    // 1) after applying: what happened
    if (applied != null) {
      return Column(children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
            child: _glass(
              radius: 28,
              fill: 0.10,
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Pill('DONE', bg: C.limeBright, fg: C.navy, size: 9, hPad: 12),
                const SizedBox(height: 12),
                for (final l in applied!)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(l, style: inter(14, w: FontWeight.w500, color: l.startsWith('✗') ? const Color(0xFFFFB4A8) : Colors.white)),
                  ),
              ]),
            ),
          ),
        ),
        _bottomButtons(
          left: GestureDetector(
            onTap: () => setState(() {
              plan = null;
              applied = null;
              txt.clear();
            }),
            child: _glass(radius: 26, padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('ASK MORE', style: inter(12, w: FontWeight.w700, color: Colors.white)))),
          ),
          right: Pressable(
            onTap: () => Navigator.pop(context, p.openProjectId),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(26)),
              child: Center(child: Text('CLOSE', style: inter(12, w: FontWeight.w800, color: C.navy))),
            ),
          ),
        ),
      ]);
    }
    final doable = p.actions.where((a) => !a.skip).toList();
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (p.reply.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _glass(
                  radius: 24,
                  fill: 0.12,
                  padding: const EdgeInsets.all(16),
                  child: Text(p.reply, style: inter(15, w: FontWeight.w400, color: Colors.white, h: 1.35)),
                ),
              ),
            for (final a in p.actions) _actionCard(a),
          ]),
        ),
      ),
      _bottomButtons(
        left: _backBtn(),
        right: doable.isEmpty
            ? const SizedBox.shrink()
            : Pressable(
                onTap: () {
                  final res = AiActions.apply(p, s);
                  setState(() => applied = res);
                  final dr = p.draft;
                  if (dr != null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      showMessageSheet(context, title: dr['title'] ?? 'MESSAGE', text: dr['text'] ?? '', phone: dr['phone'] ?? '', email: dr['email'] ?? '', subject: dr['subject'] ?? '');
                    });
                  }
                  if (p.speak != null) Briefing.speak(s, custom: p.speak);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(26)),
                  child: Center(child: Text(doable.length == 1 ? 'APPLY' : 'APPLY ALL (${doable.length})', style: inter(12, w: FontWeight.w800, color: C.navy))),
                ),
              ),
      ),
    ]);
  }

  Widget _home(AppState s, bool kb) {
    final first = s.profile.name.trim().split(RegExp(r'\s+')).first;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      AnimatedContainer(duration: const Duration(milliseconds: 300), curve: Curves.easeOut, height: kb ? 14 : 30),
      AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        child: _orb(kb ? 170 : 290),
      ),
      const SizedBox(height: 2),
      if (kNeo) const SizedBox(height: 10),
      Text('SABAAR JR. · PERSONAL ASSISTANT', style: inter(10, w: FontWeight.w800, color: C.limeBright.withOpacity(0.9))),
      const SizedBox(height: 6),
      Text(first.isEmpty ? 'Hello' : 'Hello $first', style: inter(15, w: FontWeight.w400, color: Colors.white.withOpacity(0.6))),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: Text(
          busy ? 'Thinking ...' : 'How can I help you today?',
          textAlign: TextAlign.center,
          style: kNeo ? inter(busy ? 34 : 40, w: FontWeight.w300, color: Colors.white, h: 1.08) : inter(busy ? 26 : 31, w: FontWeight.w500, color: Colors.white, h: 1.15),
        ),
      ),
      if (!kb) ...[
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 44),
          child: Text(
            'Ask me anything: create projects and tasks, edit invoices, record payments, start timers ...',
            textAlign: TextAlign.center,
            style: inter(11, color: Colors.white.withOpacity(0.5)),
          ),
        ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = plan;
    final kb = MediaQuery.of(context).viewInsets.bottom > 0;
    final dark = kNeo ? const Color(0xFF0D0D0F) : Color.lerp(C.navy, Colors.black, 0.82)!;
    final hasKey = Gateway.ready(s);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: undark(
        Scaffold(
          backgroundColor: dark,
          resizeToAvoidBottomInset: true,
          body: Stack(children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.5, 0.82, 1],
                    colors: kNeo
                        ? [dark, dark, dark, const Color(0xFF14160C)]
                        : [dark, dark, Color.lerp(dark, C.teal, 0.45)!, Color.lerp(C.teal, C.limeBright, 0.25)!.withOpacity(0.95)],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.62),
                      radius: 0.85,
                      colors: [(kNeo ? const Color(0xFF3D63FF) : C.teal).withOpacity(kNeo ? 0.16 : 0.22), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Row(children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: _glass(
                        radius: 20,
                        padding: const EdgeInsets.all(9),
                        child: const Icon(Icons.close_rounded, size: 20, color: Colors.white),
                      ),
                    ),
                    const Spacer(),
                    if (p == null) _chip(_dialects[s.voiceLocale] ?? 'AUTO', () {
                      final keys = _dialects.keys.toList();
                      s.setVoiceLocale(keys[(keys.indexOf(s.voiceLocale) + 1) % keys.length]);
                    }),
                  ]),
                ),
                Expanded(child: p != null ? _review(s, p) : _home(s, kb)),
                if (p == null) ...[
                  if (!hasKey)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                      child: GestureDetector(
                        onTap: () async {
                          if (AppConfig.hosted && AppConfig.googleReady) {
                            final e = await Account.i.signIn();
                            if (mounted) setState(() => err = e ?? '');
                            return;
                          }
                          final k = await promptText(context, title: 'GROQ KEY', hint: 'gsk_...');
                          if (k != null) await s.setGroqKey(k);
                        },
                        child: _glass(
                          radius: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          child: Row(children: [
                            Icon(Icons.key_rounded, size: 18, color: C.limeBright),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(AppConfig.hosted && AppConfig.googleReady ? 'Tap to sign in with Google. The assistant works with your account.' : 'Tap to add your free Groq key (console.groq.com). The assistant needs it.', style: inter(10.5, color: Colors.white.withOpacity(0.85))),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  if (err.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 0, 28, 10),
                      child: Text(err, textAlign: TextAlign.center, style: inter(11, w: FontWeight.w600, color: const Color(0xFFFF9C94))),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(18, 0, 18, kb ? 10 : 18),
                    child: _pill(s),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Small live waveform shown inside the input while recording.
class _BarsPainter extends CustomPainter {
  final _AiPageState s;
  _BarsPainter(this.s, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    const n = 7;
    final w = size.width / (n * 2 - 1);
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.9)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w;
    for (int i = 0; i < n; i++) {
      final amp = 0.25 + 0.75 * s.level;
      final h = (0.25 + 0.75 * (0.5 + 0.5 * math.sin(s.t * 7 + i * 0.9))) * amp;
      final x = w * (i * 2) + w / 2;
      final half = math.max(w / 2, size.height * 0.5 * h);
      canvas.drawLine(Offset(x, size.height / 2 - half), Offset(x, size.height / 2 + half), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}


/// Neo assistant backdrop: a soft living blob (lime and blue) that swells with the voice.
class _BlobPainter extends CustomPainter {
  final _AiPageState s;
  _BlobPainter(this.s, Listenable repaint) : super(repaint: repaint);

  Path _blob(Offset c, double r, double t, double lv, double seed) {
    final path = Path();
    const n = 72;
    for (int i = 0; i <= n; i++) {
      final a = i / n * math.pi * 2;
      final k = 1 + (0.07 + 0.08 * lv) * math.sin(3 * a + t * 0.9 + seed) + (0.05 + 0.06 * lv) * math.sin(5 * a - t * 1.25 + seed * 2) + 0.03 * math.sin(2 * a + t * 0.6 - seed);
      final x = c.dx + math.cos(a) * r * k;
      final y = c.dy + math.sin(a) * r * k;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final lv = s.level.clamp(0.0, 1.0).toDouble();
    final busy = s.busy || s.transcribing;
    final t = s.t * (busy ? 1.8 : 1);
    final r = size.width * (0.40 + 0.04 * lv);
    final blue = _blob(c + Offset(size.width * 0.03, size.width * 0.02), r * 1.02, t, lv, 1.7);
    final lime = _blob(c - Offset(size.width * 0.03, size.width * 0.01), r * 0.96, t * 1.1, lv, 0);
    canvas.drawPath(blue, Paint()..color = const Color(0xFF3D63FF).withOpacity(0.55)..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.07));
    canvas.drawPath(
      lime,
      Paint()
        ..shader = RadialGradient(colors: [const Color(0xFFD8FF2A).withOpacity(0.50), const Color(0xFFD8FF2A).withOpacity(0.10)], stops: const [0.4, 1]).createShader(Rect.fromCircle(center: c, radius: r * 1.2))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.05),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
