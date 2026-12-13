import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai_panel.dart';
import 'logo3d.dart';

/// The small floating 3D logo on the home screen. Tap it to open the AI assistant,
/// drag it anywhere; it remembers where you left it.
class FloatingMascot extends StatefulWidget {
  const FloatingMascot({super.key});
  @override
  State<FloatingMascot> createState() => _FloatingMascotState();
}

class _FloatingMascotState extends State<FloatingMascot> {
  static const double _size = 78;
  static const _key = 'sabaar_mascot';
  double fx = 1, fy = 1; // position as a fraction of the free area
  bool dragging = false;

  @override
  void initState() {
    super.initState();
    _load();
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

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return LayoutBuilder(builder: (context, c) {
      final minX = 6.0;
      final maxX = c.maxWidth - _size - 6;
      final minY = mq.padding.top + 8;
      final maxY = c.maxHeight - _size - (96 + mq.padding.bottom);
      final left = minX + fx * (maxX - minX);
      final top = minY + fy * (maxY - minY);
      return Stack(children: [
        Positioned(
          left: left,
          top: top,
          width: _size,
          height: _size,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              showAiAssistant(context);
            },
            onPanStart: (_) {
              HapticFeedback.lightImpact();
              setState(() => dragging = true);
            },
            onPanUpdate: (d) {
              setState(() {
                final nx = (left + d.delta.dx - minX) / (maxX - minX);
                final ny = (top + d.delta.dy - minY) / (maxY - minY);
                fx = nx.clamp(0.0, 1.0).toDouble();
                fy = ny.clamp(0.0, 1.0).toDouble();
              });
            },
            onPanEnd: (_) {
              setState(() => dragging = false);
              _save();
            },
            child: AnimatedScale(
              scale: dragging ? 1.18 : 1,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              child: Logo3D(size: _size, layers: 9, floor: false, energyOf: () => dragging ? 0.8 : 0.25),
            ),
          ),
        ),
      ]);
    });
  }
}
