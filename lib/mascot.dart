import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai_panel.dart';
import 'bot_head.dart';
import 'l10n.dart';
import 'models.dart';
import 'theme.dart';

/// The assistant on the home screen. It reacts to what is happening in the app:
/// late work worries it, a running timer makes it focus, finishing everything makes it cheer.
/// Tap it to open the AI assistant, drag it anywhere; it remembers where you leave it.
class FloatingMascot extends StatefulWidget {
  const FloatingMascot({super.key});
  @override
  State<FloatingMascot> createState() => _FloatingMascotState();
}

class _FloatingMascotState extends State<FloatingMascot> {
  static const double _size = 84;
  static const _key = 'sabaar_mascot';
  double fx = 1, fy = 1;
  bool dragging = false;
  BotMood? temp; // short reaction (tap / drag)
  Timer? tempTimer, bubbleTimer;
  String? bubble;
  BotMood? lastMood;
  Offset look = Offset.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    tempTimer?.cancel();
    bubbleTimer?.cancel();
    super.dispose();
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

  BotMood _moodFor(AppState s) {
    if (s.runningTimer != null) return BotMood.focused;
    final h = DateTime.now().hour;
    final late = s.overdue.isNotEmpty ||
        s.projects.any((p) => p.tasks.any((t) => !t.done && dayOf(t.due).isBefore(s.today)));
    if (late) return BotMood.worried;
    final todays = s.projects.expand((p) => p.tasks).where((t) => dayOf(t.due) == s.today).toList();
    if (todays.isNotEmpty && todays.every((t) => t.done)) return BotMood.happy;
    if (h >= 23 || h < 6) return BotMood.sleepy;
    return BotMood.idle;
  }

  String? _lineFor(BotMood m) => switch (m) {
        BotMood.focused => 'Timer is running',
        BotMood.worried => 'Some work is late',
        BotMood.happy => 'All done today!',
        BotMood.sleepy => 'Time to rest',
        _ => null,
      };

  void _say(String? text) {
    bubbleTimer?.cancel();
    if (text == null) return;
    setState(() => bubble = text);
    bubbleTimer = Timer(const Duration(seconds: 4), () {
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

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final base = _moodFor(s);
    if (lastMood != base) {
      final first = lastMood == null;
      lastMood = base;
      if (!first) {
        final line = _lineFor(base);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _say(line);
        });
      }
    }
    final mood = dragging ? BotMood.surprised : (temp ?? base);
    final mq = MediaQuery.of(context);
    return LayoutBuilder(builder: (context, c) {
      const minX = 6.0;
      final maxX = c.maxWidth - _size - 6;
      final minY = mq.padding.top + 26;
      final maxY = c.maxHeight - _size - (92 + mq.padding.bottom);
      final left = minX + fx * (maxX - minX);
      final top = minY + fy * (maxY - minY);
      final onRight = fx > 0.5;
      return Stack(clipBehavior: Clip.none, children: [
        if (bubble != null)
          Positioned(
            left: onRight ? null : left + _size * 0.7,
            right: onRight ? (c.maxWidth - left - _size * 0.3) : null,
            top: top - 6,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: C.cream,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: C.sh(30), blurRadius: 10, offset: const Offset(0, 3))],
                ),
                child: Text(bubble!, style: inter(10.5, w: FontWeight.w700, color: C.ink)),
              ),
            ),
          ),
        Positioned(
          left: left,
          top: top,
          width: _size,
          height: _size,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              _react(BotMood.happy, ms: 700);
              Future.delayed(const Duration(milliseconds: 450), () {
                if (mounted) showAiAssistant(context);
              });
            },
            onPanStart: (_) {
              HapticFeedback.lightImpact();
              setState(() => dragging = true);
            },
            onPanUpdate: (d) {
              setState(() {
                fx = ((left + d.delta.dx - minX) / (maxX - minX)).clamp(0.0, 1.0).toDouble();
                fy = ((top + d.delta.dy - minY) / (maxY - minY)).clamp(0.0, 1.0).toDouble();
                look = Offset((d.delta.dx / 6).clamp(-1.0, 1.0).toDouble(), (d.delta.dy / 6).clamp(-1.0, 1.0).toDouble());
              });
            },
            onPanEnd: (_) {
              setState(() {
                dragging = false;
                look = Offset.zero;
              });
              _react(BotMood.happy, ms: 900);
              _save();
            },
            child: AnimatedScale(
              scale: dragging ? 1.15 : 1,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              child: BotHead(size: _size, mood: mood, look: look, dragging: dragging),
            ),
          ),
        ),
      ]);
    });
  }
}
