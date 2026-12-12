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
import 'ai_service.dart';
import 'dialogs.dart';
import 'l10n.dart';
import 'models.dart';
import 'screens/project_screen.dart';
import 'logo_path.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens the AI assistant full screen. When it creates a project, that project is opened.
Future<void> showAiAssistant(BuildContext context) async {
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
  AiPlan? plan;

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
  bool _whisper(AppState s) => !kIsWeb && s.groqKey.trim().isNotEmpty && s.voiceEngine != 'device';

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
      _amp = rec.onAmplitudeChanged(const Duration(milliseconds: 90)).listen((a) {
        level = ((a.current + 45) / 45).clamp(0.0, 1.0);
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

  Future<void> _send(AppState s) async {
    if (busy || transcribing) return;
    if (listening) await stt.stop();
    if (recording) await _toggleWhisper(s);
    focus.unfocus();
    final q = txt.text.trim();
    if (q.isEmpty) return;
    setState(() {
      busy = true;
      err = '';
      listening = false;
    });
    try {
      final r = await AiService.plan(q, s);
      if (mounted) setState(() => plan = r);
    } on AiException catch (e) {
      if (mounted) setState(() => err = e.message);
    } catch (_) {
      if (mounted) setState(() => err = 'Something went wrong. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  // ---------------------------------------------------------------- pieces
  Widget _glass({required Widget child, double radius = 28, EdgeInsetsGeometry? padding, double fill = 0.10}) => ClipRRect(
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

  Widget _orb(double size) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _Logo3DPainter(this, _frame)),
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
      padding: const EdgeInsetsDirectional.fromSTEB(22, 6, 8, 6),
      child: Row(children: [
        Expanded(
          child: active || transcribing
              ? Row(children: [
                  if (active) _bars(),
                  if (active) const SizedBox(width: 12),
                  Flexible(
                    child: Text(transcribing ? 'Writing it down ...' : 'Listening ... tap to stop',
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
              decoration: BoxDecoration(shape: BoxShape.circle, color: active ? C.red : Colors.transparent),
              child: Icon(active ? Icons.stop_rounded : Icons.graphic_eq_rounded, size: 24, color: Colors.white),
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

  Widget _review(AppState s, AiPlan p) {
    final exists = p.project.isNotEmpty && s.projects.any((x) => x.name.trim().toLowerCase() == p.project.trim().toLowerCase());
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
          child: _glass(
            radius: 28,
            fill: 0.10,
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Pill(exists ? 'ADD TO EXISTING' : 'NEW PROJECT', bg: exists ? C.limeBright : C.teal, fg: C.navy, size: 9, hPad: 12),
              ]),
              const SizedBox(height: 10),
              Text(p.project.isEmpty ? 'NEW PROJECT' : p.project.toUpperCase(), style: inter(22, w: FontWeight.w700, color: Colors.white)),
              if (p.client.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(p.client, style: inter(12.5, w: FontWeight.w300, color: Colors.white.withOpacity(0.8))),
              ],
              const SizedBox(height: 14),
              if (p.tasks.isEmpty)
                Text('No tasks', style: inter(12, color: Colors.white.withOpacity(0.6)))
              else
                for (final tk in p.tasks)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.radio_button_unchecked_rounded, size: 16, color: Colors.white.withOpacity(0.8))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tk.name, style: inter(14, w: FontWeight.w500, color: Colors.white)),
                          const SizedBox(height: 5),
                          Wrap(spacing: 6, runSpacing: 5, children: [
                            Pill(dPill(tk.due ?? s.today.add(const Duration(days: 1))), bg: C.lime, fg: C.navy, size: 9, hPad: 10),
                            if (tk.price > 0) Pill('${money(tk.price)} ${tk.cur}', bg: C.limeBright, fg: C.navy, size: 9, hPad: 10),
                            if (tk.prio != Prio.normal) Pill(prioLabel(tk.prio), bg: prioBg(tk.prio), fg: prioFg(tk.prio), size: 9, hPad: 10),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => plan = null),
              child: _glass(
                radius: 26,
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(child: Text('BACK', style: inter(12, w: FontWeight.w700, color: Colors.white))),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Pressable(
              onTap: () {
                final made = s.addPlannedProject(name: p.project, clientName: p.client, existing: p.existing, tasks: p.tasks);
                Navigator.pop(context, made.id);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(color: C.limeBright, borderRadius: BorderRadius.circular(26)),
                child: Center(child: Text('CREATE', style: inter(12, w: FontWeight.w800, color: C.navy))),
              ),
            ),
          ),
        ]),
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
      const SizedBox(height: 4),
      Text(first.isEmpty ? 'Hello' : 'Hello $first', style: inter(15, w: FontWeight.w400, color: Colors.white.withOpacity(0.6))),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: Text(
          busy ? 'Thinking ...' : 'How can I help you today?',
          textAlign: TextAlign.center,
          style: inter(busy ? 26 : 31, w: FontWeight.w500, color: Colors.white, h: 1.15),
        ),
      ),
      if (!kb) ...[
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 44),
          child: Text(
            'Say or type a project and its tasks. Dates and prices are welcome.',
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
    final dark = Color.lerp(C.navy, Colors.black, 0.82)!;
    final hasKey = s.groqKey.trim().isNotEmpty;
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
                    colors: [dark, dark, Color.lerp(dark, C.teal, 0.45)!, Color.lerp(C.teal, C.limeBright, 0.25)!.withOpacity(0.95)],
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
                      colors: [C.teal.withOpacity(0.22), Colors.transparent],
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
                              child: Text('Tap to add your free Groq key (console.groq.com). The assistant needs it.', style: inter(10.5, color: Colors.white.withOpacity(0.85))),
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

/// The Sabaar cactus as a floating piece of thick, iridescent glass:
/// stacked layers give the depth, a perspective turn gives the 3D, and the
/// colours slide between the app's navy, teal and lime.
class _Logo3DPainter extends CustomPainter {
  final _AiPageState s;
  _Logo3DPainter(this.s, Listenable repaint) : super(repaint: repaint);

  static const _layers = 24;
  static const _depth = 3.6; // thickness, in the logo's 24-unit grid

  Color _ramp(double v) {
    v = v.clamp(0.0, 1.0).toDouble();
    final stops = <Color>[
      Color.lerp(C.navy, Colors.black, 0.55)!,
      C.navy,
      C.teal,
      Color.lerp(C.teal, Colors.white, 0.55)!,
      C.limeBright,
      Colors.white,
    ];
    final x = v * (stops.length - 1);
    final i = x.floor().clamp(0, stops.length - 2);
    return Color.lerp(stops[i], stops[i + 1], x - i)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = s.energy;
    final ph = s.phase * 2 * math.pi;
    final yaw = 0.72 * math.sin(ph * 0.9) + 0.10 * math.sin(ph * 2.3);
    final pitch = 0.24 * math.sin(ph * 0.67 + 1.0);
    final sc = size.shortestSide * (0.50 + 0.03 * e) / 24;
    final bob = math.sin(s.t * 1.5) * size.height * 0.02;
    final c = Offset(size.width / 2, size.height / 2 - size.height * 0.02 + bob);

    // halo behind the glass
    final glowR = size.shortestSide * (0.46 + 0.10 * e);
    canvas.drawCircle(
      c,
      glowR,
      Paint()..shader = RadialGradient(colors: [C.teal.withOpacity(0.34 + 0.22 * e), C.limeBright.withOpacity(0.06), Colors.transparent], stops: const [0, 0.55, 1]).createShader(Rect.fromCircle(center: c, radius: glowR)),
    );

    // soft floor glow that shrinks as the logo rises
    final lift = (bob / (size.height * 0.02) + 1) / 2; // 0..1
    final floorC = Offset(size.width / 2, size.height * 0.9);
    canvas.save();
    canvas.translate(floorC.dx, floorC.dy);
    canvas.scale(1, 0.16);
    canvas.drawCircle(
      Offset.zero,
      size.shortestSide * (0.30 - 0.03 * lift),
      Paint()..shader = RadialGradient(colors: [C.limeBright.withOpacity(0.38 + 0.2 * e), Colors.transparent]).createShader(Rect.fromCircle(center: Offset.zero, radius: size.shortestSide * 0.3)),
    );
    canvas.restore();

    Matrix4 m(double z) => Matrix4.identity()
      ..translate(c.dx, c.dy)
      ..setEntry(3, 2, -1 / (size.shortestSide * 2.6))
      ..rotateX(pitch)
      ..rotateY(yaw)
      ..translate(0.0, 0.0, z * sc)
      ..scale(sc)
      ..translate(-12.0, -12.0);

    // glow hugging the silhouette
    canvas.save();
    canvas.transform(m(0).storage);
    canvas.drawPath(
      kCactus,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5)
        ..color = C.limeBright.withOpacity(0.28 + 0.3 * e),
    );
    canvas.restore();

    // the body: layers from back to front
    final shift = yaw * 0.28;
    for (int i = 0; i <= _layers; i++) {
      final u = i / _layers;
      final z = (u - 0.5) * _depth;
      canvas.save();
      canvas.transform(m(z).storage);
      final col = _ramp(0.12 + 0.78 * u + shift);
      canvas.drawPath(kCactus, Paint()..color = C.navy.withOpacity(0.05)..isAntiAlias = true);
      canvas.drawPath(
        kCactus,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..isAntiAlias = true
          ..color = col.withOpacity(0.50 + 0.35 * u),
      );
      canvas.restore();
    }

    // front face
    canvas.save();
    canvas.transform(m(_depth / 2).storage);
    const box = Rect.fromLTWH(0, 0, 24, 24);
    canvas.drawPath(
      kCactus,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [C.teal.withOpacity(0.40), Color.lerp(C.navy, Colors.black, 0.4)!.withOpacity(0.62), Color.lerp(C.navy, Colors.black, 0.5)!.withOpacity(0.62), C.limeBright.withOpacity(0.28)],
          stops: const [0, 0.4, 0.72, 1],
        ).createShader(box),
    );
    // bright, colour-shifting rim
    canvas.drawPath(
      kCactus,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.42
        ..shader = SweepGradient(
          center: Alignment.center,
          transform: GradientRotation(ph * 0.8),
          colors: [C.limeBright, Colors.white, C.teal, Color.lerp(C.teal, Colors.white, 0.6)!, C.limeBright],
        ).createShader(box),
    );
    // specular streak
    canvas.drawPath(
      kCactus,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.55)
        ..shader = LinearGradient(
          begin: Alignment(-1 + 0.6 * math.sin(ph), -1),
          end: Alignment(0.2, 0.5),
          colors: [Colors.white.withOpacity(0.95), Colors.white.withOpacity(0)],
        ).createShader(box),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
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
