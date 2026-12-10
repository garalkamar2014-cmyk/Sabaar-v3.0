import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'ai_service.dart';
import 'dialogs.dart';
import 'l10n.dart';
import 'models.dart';
import 'screens/project_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Microphone button for page headers.
class VoiceBtn extends StatelessWidget {
  const VoiceBtn({super.key});
  @override
  Widget build(BuildContext context) => SquareBtn(
        bg: C.limeBright,
        onTap: () => showAiAssistant(context),
        child: Icon(Icons.mic_rounded, size: 20, color: C.navy),
      );
}

Future<void> showAiAssistant(BuildContext context) async {
  final id = await showPopup<String>(context, (ctx) => const _AiPanel());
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

class _AiPanel extends StatefulWidget {
  const _AiPanel();
  @override
  State<_AiPanel> createState() => _AiPanelState();
}

class _AiPanelState extends State<_AiPanel> {
  final txt = TextEditingController();
  final stt = SpeechToText();
  bool ready = false;
  bool listening = false;
  bool busy = false;
  String err = '';
  String base = '';
  AiPlan? plan;

  @override
  void dispose() {
    stt.cancel();
    txt.dispose();
    super.dispose();
  }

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

  Future<void> _toggle(AppState s) async {
    if (listening) {
      await stt.stop();
      if (mounted) setState(() => listening = false);
      return;
    }
    if (!ready) {
      ready = await stt.initialize(
        onStatus: (st) {
          if (mounted && (st == 'done' || st == 'notListening')) setState(() => listening = false);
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
    setState(() {
      listening = true;
      err = '';
    });
    await stt.listen(
      onResult: (r) {
        if (!mounted) return;
        setState(() {
          final t = r.recognizedWords;
          txt.text = base.isEmpty ? t : '$base $t';
          txt.selection = TextSelection.collapsed(offset: txt.text.length);
        });
      },
      localeId: loc,
      listenFor: const Duration(seconds: 90),
      pauseFor: const Duration(seconds: 6),
    );
  }

  Future<void> _understand(AppState s) async {
    if (listening) await stt.stop();
    final t = txt.text.trim();
    if (t.isEmpty) return;
    setState(() {
      busy = true;
      err = '';
      listening = false;
    });
    try {
      final r = await AiService.plan(t, s);
      if (mounted) setState(() => plan = r);
    } on AiException catch (e) {
      if (mounted) setState(() => err = e.message);
    } catch (_) {
      if (mounted) setState(() => err = 'Something went wrong. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _review(AppState s, AiPlan p) {
    final exists = s.projects.any((x) => x.name.trim().toLowerCase() == p.project.trim().toLowerCase() && p.project.isNotEmpty);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('REVIEW', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(p.project.isEmpty ? 'NEW PROJECT' : p.project.toUpperCase(), style: inter(14, w: FontWeight.w700, color: C.popupInk))),
              Pill(exists ? 'ADD TO EXISTING' : 'NEW PROJECT', bg: exists ? C.limeBright : C.teal, fg: C.navy, size: 9, hPad: 12),
            ]),
            if (p.client.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(p.client, style: inter(11, w: FontWeight.w300, color: C.popupInk)),
            ],
            const SizedBox(height: 10),
            if (p.tasks.isEmpty)
              Text('No tasks', style: inter(11, color: C.muted))
            else
              for (final t in p.tasks)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.radio_button_unchecked_rounded, size: 14, color: C.popupInk)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.name, style: inter(12, w: FontWeight.w500, color: C.popupInk)),
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, runSpacing: 4, children: [
                          Pill(dPill(t.due ?? s.today.add(const Duration(days: 1))), bg: C.lime, fg: C.navy, size: 9, hPad: 10),
                          if (t.price > 0) Pill('${money(t.price)} ${t.cur}', bg: C.limeBright, fg: C.navy, size: 9, hPad: 10),
                          if (t.prio != Prio.normal) Pill(prioLabel(t.prio), bg: prioBg(t.prio), fg: prioFg(t.prio), size: 9, hPad: 10),
                        ]),
                      ]),
                    ),
                  ]),
                ),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PBtn('BACK', () => setState(() => plan = null))),
          const SizedBox(width: 8),
          Expanded(
            child: PBtn('CREATE', () {
              final made = s.addPlannedProject(name: p.project, clientName: p.client, existing: p.existing, tasks: p.tasks);
              Navigator.pop(context, made.id);
            }, primary: true),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = plan;
    if (p != null) return _review(s, p);
    final hasKey = s.groqKey.trim().isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('AI ASSISTANT', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 4),
        Text('Say or type a project and its tasks. Include dates and prices if you like.', style: inter(10.5, color: C.muted)),
        const SizedBox(height: 14),
        TField(controller: txt, hint: 'e.g. New project Nile Cafe branding for Mona: logo by Sunday 3000 EGP, menu design next week', maxLines: 5),
        const SizedBox(height: 12),
        Row(children: [
          Pressable(
            onTap: () => _toggle(s),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: listening ? C.red : C.navy, shape: BoxShape.circle),
              child: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, size: 26, color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(listening ? 'Listening ... tap to stop' : 'Tap the microphone and speak', style: inter(11, w: FontWeight.w500, color: C.popupInk)),
          ),
          GestureDetector(
            onTap: () {
              final keys = _dialects.keys.toList();
              s.setVoiceLocale(keys[(keys.indexOf(s.voiceLocale) + 1) % keys.length]);
            },
            child: Pill(_dialects[s.voiceLocale] ?? 'AUTO', bg: C.popupCell, fg: C.popupInk, size: 9, hPad: 12),
          ),
        ]),
        if (!hasKey) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('The assistant needs a free Groq key. Create one at console.groq.com (no card needed) and paste it here once.', style: inter(10.5, color: C.popupInk)),
              const SizedBox(height: 10),
              PBtn('ADD KEY', () async {
                final k = await promptText(context, title: 'GROQ KEY', hint: 'gsk_...');
                if (k != null) await s.setGroqKey(k);
              }),
            ]),
          ),
        ],
        if (err.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(err, style: inter(10.5, w: FontWeight.w600, color: C.red)),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(context))),
          const SizedBox(width: 8),
          Expanded(child: PBtn(busy ? 'THINKING ...' : 'UNDERSTAND', () {
            if (!busy && hasKey) _understand(s);
          }, primary: true)),
        ]),
      ],
    );
  }
}
