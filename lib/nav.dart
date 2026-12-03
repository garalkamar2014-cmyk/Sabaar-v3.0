import 'dart:ui';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'dialogs.dart';
import 'models.dart';
import 'screens/project_screen.dart';
import 'theme.dart';
import 'widgets.dart';
import 'l10n.dart';

class _Mi {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  _Mi(this.label, this.icon, this.onTap);
}

/// Floating liquid-glass nav pill + detached plus capsule + the plus menu.
class NavLayer extends StatefulWidget {
  final int index;
  final ValueChanged<int>? onTab;
  final bool spacesMode;
  const NavLayer({super.key, required this.index, this.onTab, this.spacesMode = false});

  @override
  State<NavLayer> createState() => _NavLayerState();
}

class _NavLayerState extends State<NavLayer> {
  bool open = false;

  void _close() => setState(() => open = false);

  Future<void> _newProject() async {
    _close();
    final s = context.read<AppState>();
    final p = s.newProject();
    Navigator.of(context).push(CupertinoPageRoute(builder: (_) => ProjectScreen(id: p.id, isNew: true)));
  }

  Future<void> _newInvoice() async {
    _close();
    final s = context.read<AppState>();
    if (s.projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create a project first in this space')));
      return;
    }
    final p = await pickProject(context);
    if (p == null || !mounted) return;
    final inv = s.newInvoice(p);
    if (inv == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Finish some tasks first. Only finished tasks are invoiced.')),
      );
      return;
    }
    await showInvoicePopup(context, inv.id, edit: true);
  }

  void _ai() {
    _close();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('AI mode is coming soon')));
  }

  Future<void> _newSpace() async {
    _close();
    await showSpaceDialog(context);
  }

  Widget _navSq(int i, IconData icon) {
    final on = widget.index == i;
    return GestureDetector(
      onTap: () {
        if (widget.index != i) tick();
        widget.onTab?.call(i);
      },
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 43,
        height: 43,
        child: Icon(icon, size: 22, color: on ? C.cream : const Color(0xFFE9ECEF)),
      ),
    );
  }

  Widget _navRow() => SizedBox(
        width: 43.0 * 3 + 20,
        height: 43,
        child: Stack(children: [
          for (int i = 0; i < 3; i++)
            Positioned(
              left: i * 53.0,
              child: Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(color: C.navInactive, borderRadius: BorderRadius.circular(17)),
              ),
            ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            left: widget.index.clamp(0, 2) * 53.0,
            child: Container(
              width: 43,
              height: 43,
              decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(17)),
            ),
          ),
          for (final e in [(0, Icons.pie_chart_rounded), (1, Icons.description_rounded), (2, Icons.receipt_rounded)])
            Positioned(left: e.$1 * 53.0, child: _navSq(e.$1, e.$2)),
        ]),
      );

  Widget _plus() => GestureDetector(
        onTap: () {
          tick();
          setState(() => open = !open);
        },
        child: Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(17),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 3))],
          ),
          child: AnimatedRotation(
            turns: open ? 0.125 : 0,
            duration: const Duration(milliseconds: 180),
            child: Icon(Icons.add_rounded, size: 32, color: C.navy),
          ),
        ),
      );

  Widget _menu() {
    final items = widget.spacesMode
        ? [_Mi('NEW\nSPACE', Icons.public_rounded, _newSpace)]
        : [
            _Mi('AI\nMODE', Icons.settings_voice_rounded, _ai),
            _Mi('NEW\nINVOICE', Icons.receipt_long_rounded, _newInvoice),
            _Mi('NEW\nPROJECT', Icons.note_add_rounded, _newProject),
          ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (int k = 0; k < items.length; k++)
          _pop(k, items.length, items[k]),
      ],
    );
  }

  Widget _pop(int k, int n, _Mi m) {
    // items closest to the plus button appear first
    final delay = (n - 1 - k) * 0.12;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + ((n - 1 - k) * 60)),
      curve: Interval(delay.clamp(0.0, 0.5).toDouble(), 1, curve: Curves.easeOutBack),
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(offset: Offset(0, (1 - t) * 24), child: Transform.scale(scale: 0.85 + 0.15 * t, alignment: Alignment.bottomRight, child: child)),
      ),
      child: _row(m),
    );
  }

  Widget _row(_Mi m) {
    return Column(
      children: [
          Pressable(
            onTap: m.onTap,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(m.label, textAlign: TextAlign.right, style: inter(16, w: FontWeight.w800, color: Colors.white, h: 1.12)),
                  const SizedBox(width: 14),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Icon(m.icon, size: 28, color: C.navy),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom + 36;
    // the floating nav keeps the same layout in both languages
    return Directionality(textDirection: TextDirection.ltr, child: _layer(context, bottom));
  }

  Widget _layer(BuildContext context, double bottom) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (open)
          Positioned.fill(
            child: GestureDetector(
              onTap: _close,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 220),
                builder: (context, t, _) => BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12 * t, sigmaY: 12 * t),
                  child: Container(color: Color.fromRGBO(15, 22, 38, 0.55 * t)),
                ),
              ),
            ),
          ),
        if (open) Positioned(right: 62, bottom: bottom + 78, child: _menu()),
        Positioned(
          left: 0,
          right: 0,
          bottom: bottom,
          child: Padding(
            padding: EdgeInsets.only(right: widget.spacesMode ? 52 : 0),
            child: Row(
              mainAxisAlignment: widget.spacesMode ? MainAxisAlignment.end : MainAxisAlignment.center,
              children: [
                if (!widget.spacesMode) ...[
                  Glass(
                    radius: 33,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    child: _navRow(),
                  ),
                  const SizedBox(width: 9),
                ],
                Glass(
                  radius: 33,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                  child: _plus(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
