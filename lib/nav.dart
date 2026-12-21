import 'dart:ui';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'ai_panel.dart';
import 'bot_head.dart';
import 'reminders.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      BotBrain.i.setEnabled(true);
      Reminders.i.start(context.read<AppState>());
    });
  }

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
    showAiAssistant(context);
  }

  Future<void> _newSpace() async {
    _close();
    await showSpaceDialog(context);
  }

  static const double _h = 56; // height of the glass bar and of the plus button
  static const double _ih = 44; // height of a tab inside the bar
  static const double _pad = 6;
  static const double _gap = 4;
  static const double _plusGap = 10;
  static const _tabs = [
    (Icons.pie_chart_rounded, 'TODAY'),
    (Icons.description_rounded, 'PROJECTS'),
    (Icons.receipt_rounded, 'INVOICES'),
  ];

  TextStyle get _labelStyle => inter(13, w: FontWeight.w700, color: C.navy);

  double _labelW(String t) {
    final tp = TextPainter(text: TextSpan(text: t, style: _labelStyle), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    return tp.width;
  }

  /// width of the open (selected) tab: icon + label
  double _pillW(int i) => 14 + 22 + 8 + _labelW(tr(_tabs[i].$2)) + 16;

  double get _barW {
    final on = widget.index.clamp(0, 2);
    return _pad * 2 + _pillW(on) + _ih * 2 + _gap * 2;
  }

  double get _rowW => _barW + _plusGap + _h;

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
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        width: on ? _pillW(i) : _ih,
        height: _ih,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_ih / 2),
          color: kNeo && on ? C.limeBright : null,
          gradient: on && !kNeo
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white.withOpacity(0.92), Colors.white.withOpacity(0.62)],
                )
              : null,
          border: on && !kNeo ? Border.all(color: Colors.white.withOpacity(0.95), width: 1.2) : null,
          boxShadow: on && !kNeo ? [BoxShadow(color: Colors.black.withOpacity(0.10), blurRadius: 10, offset: const Offset(0, 3))] : null,
        ),
        child: Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            left: on ? 14 : (_ih - 22) / 2,
            top: (_ih - 22) / 2,
            child: Icon(e.$1, size: 22, color: kNeo ? (on ? C.navy : (kNeoLight ? C.navy.withOpacity(0.5) : Colors.white.withOpacity(0.7))) : (on ? C.navy : C.navy.withOpacity(0.62))),
          ),
          Positioned(
            left: 44,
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

  Widget _navRow() => AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        width: _barW,
        height: _h,
        child: LiquidGlass(
          radius: _h / 2,
          tint: kNeo ? (kNeoLight ? Colors.white : const Color(0xFF26262A)) : Colors.white,
          opacity: kNeo ? 0.92 : 0.16,
          blur: 14,
          padding: const EdgeInsets.all(_pad),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: _gap),
                _tab(i),
              ],
            ],
          ),
        ),
      );

  Widget _plus() => GestureDetector(
        onTap: () {
          tick();
          setState(() => open = !open);
        },
        child: LiquidGlass(
          width: _h,
          height: _h,
          radius: _h / 2,
          tint: C.limeBright,
          opacity: kNeo ? 1.0 : 0.5,
          blur: 14,
          child: Center(
            child: AnimatedRotation(
              turns: open ? 0.125 : 0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: Icon(Icons.add_rounded, size: 30, color: C.navy),
            ),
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
            _Mi('PERSONAL\nASSISTANT', Icons.settings_voice_rounded, _ai),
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
      builder: (context, t, child) => Transform.translate(offset: Offset(0, (1 - t) * 24), child: Transform.scale(scale: 0.85 + 0.15 * t, alignment: Alignment.bottomRight, child: child)),
      child: kNeo ? _neoRow(m, k == 0) : _row(m),
    );
  }

  Widget _neoRow(_Mi m, bool first) {
    const ink = Color(0xFF15161A);
    final fill = first ? C.limeBright : (kNeoLight ? Colors.white : const Color(0xFF26262A));
    final txt = first ? ink : C.fg;
    return Pressable(
      onTap: m.onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          width: 236,
          padding: const EdgeInsets.fromLTRB(26, 8, 8, 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(34),
            boxShadow: kNeoLight ? [BoxShadow(color: Colors.black.withOpacity(0.10), blurRadius: 18, offset: const Offset(0, 6))] : null,
          ),
          child: Row(children: [
            Expanded(child: Text(tr(m.label).replaceAll('\n', ' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(13, w: FontWeight.w600, color: txt, ls: 0.6))),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: first ? ink : C.limeBright, shape: BoxShape.circle),
              child: Icon(m.icon, size: 22, color: first ? C.limeBright : ink),
            ),
          ]),
        ),
      ),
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
                  LiquidGlass(
                    width: 56,
                    height: 56,
                    radius: 20,
                    opacity: 0.16,
                    blur: 14,
                    child: Center(child: Icon(m.icon, size: 27, color: Colors.white)),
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
                  child: Container(color: kNeoLight ? Color.fromRGBO(240, 240, 236, 0.72 * t) : Color.fromRGBO(15, 22, 38, 0.55 * t)),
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
                if (!widget.spacesMode) ...[_navRow(), const SizedBox(width: _plusGap)],
                _plus(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
