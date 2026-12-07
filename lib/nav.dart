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
        const SnackBar(content: Text('Nothing left to invoice.')),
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

  static const double _h = 48; // height of every nav item
  static const double _gap = 6;
  static const _tabs = [
    (Icons.pie_chart_rounded, 'TODAY'),
    (Icons.description_rounded, 'PROJECTS'),
    (Icons.receipt_rounded, 'INVOICES'),
  ];
  static List<BoxShadow> get _shadow => [BoxShadow(color: C.sh(0x1F), blurRadius: 14, offset: const Offset(0, 6))];

  TextStyle get _labelStyle => inter(13, w: FontWeight.w700, color: C.navy);

  double _labelW(String t) {
    final tp = TextPainter(text: TextSpan(text: t, style: _labelStyle), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    return tp.width;
  }

  /// width of the open (selected) tab: icon + label
  double _pillW(int i) => 16 + 22 + 8 + _labelW(tr(_tabs[i].$2)) + 18;

  double get _rowW {
    final on = widget.index.clamp(0, 2);
    return _pillW(on) + _h * 2 + _h + _gap * 3;
  }

  Widget _tab(int i) {
    final on = widget.index == i;
    final e = _tabs[i];
    return GestureDetector(
      onTap: () {
        if (widget.index != i) tick();
        widget.onTab?.call(i);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        width: on ? _pillW(i) : _h,
        height: _h,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: on ? Colors.white : Colors.white.withOpacity(0.38),
          borderRadius: BorderRadius.circular(_h / 2),
          border: on ? null : Border.all(color: Colors.white.withOpacity(0.8), width: 1.4),
          boxShadow: _shadow,
        ),
        child: Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            left: on ? 16 : (_h - 22) / 2 - 1.4,
            top: (_h - 22) / 2 - (on ? 0 : 1.4),
            child: Icon(e.$1, size: 22, color: on ? C.navy : C.navy.withOpacity(0.5)),
          ),
          Positioned(
            left: 46,
            top: 0,
            bottom: 0,
            child: Center(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: on ? 1 : 0,
                child: Text(e.$2, maxLines: 1, softWrap: false, style: _labelStyle),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _navRow() => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < 3; i++) ...[
            _tab(i),
            const SizedBox(width: _gap),
          ],
        ],
      );

  Widget _plus() => GestureDetector(
        onTap: () {
          tick();
          setState(() => open = !open);
        },
        child: Container(
          width: _h,
          height: _h,
          decoration: BoxDecoration(color: C.limeBright, shape: BoxShape.circle, boxShadow: _shadow),
          child: AnimatedRotation(
            turns: open ? 0.125 : 0,
            duration: const Duration(milliseconds: 180),
            child: Icon(Icons.add_rounded, size: 30, color: C.navy),
          ),
        ),
      );

  /// distance from the screen's right edge to the right edge of the plus button
  double _plusRight(BuildContext context) {
    if (widget.spacesMode) return 62;
    return (MediaQuery.of(context).size.width - _rowW) / 2;
  }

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
        if (open)
          Positioned(
            right: _plusRight(context) - 4,
            bottom: bottom + _h + 14,
            child: _menu(),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: bottom,
          child: Padding(
            padding: EdgeInsets.only(right: widget.spacesMode ? 62 : 0),
            child: Row(
              mainAxisAlignment: widget.spacesMode ? MainAxisAlignment.end : MainAxisAlignment.center,
              children: [
                if (!widget.spacesMode) _navRow(),
                _plus(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
