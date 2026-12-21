import 'package:flutter/material.dart' hide Text;
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

/// Shared layout for the pages opened from the avatar menu.
class SubPage extends StatelessWidget {
  final String title;
  final String? sub;
  final List<Widget> actions;
  final List<Widget> children;
  const SubPage({super.key, required this.title, this.sub, this.actions = const [], required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: AppBackground(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 60),
          children: [
            PageHeader(
              title: title,
              sub: sub,
              leading: SquareBtn(
                bg: C.cream,
                onTap: () => Navigator.of(context).maybePop(),
                child: Icon(Icons.arrow_back_rounded, size: 20, color: kNeo ? const Color(0xFF15161A) : C.navy),
              ),
              actions: actions,
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

Widget sectionLabel(String t) => Padding(
      padding: const EdgeInsetsDirectional.only(start: 32, bottom: 10, top: 6),
      child: Text(t, style: kNeo ? inter(22, w: FontWeight.w300) : inter(14, w: FontWeight.w800)),
    );

/// A rounded settings row: title + optional sub-title on the left, trailing widget on the right.
class SettingRow extends StatelessWidget {
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  const SettingRow({super.key, required this.title, this.sub, this.trailing, this.onTap, this.danger = false});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.98,
      haptic: onTap != null,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        margin: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 9),
        padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 14, 8),
        decoration: cardDeco(22),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title, style: inter(13.5, w: FontWeight.w600, color: danger ? C.red : C.ink)),
                  if (sub != null) Text(sub!, style: inter(9.5, w: FontWeight.w400, color: C.muted)),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class MiniSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const MiniSwitch({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        tick();
        onChanged(!value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        width: 46,
        height: 26,
        padding: const EdgeInsets.all(3),
        alignment: value ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        decoration: BoxDecoration(color: kNeo ? (value ? C.limeBright : C.chipDark) : (value ? C.teal : const Color(0xFFC9CDD2)), borderRadius: BorderRadius.circular(14)),
        child: Container(width: 20, height: 20, decoration: BoxDecoration(color: kNeo && value ? const Color(0xFF15161A) : (kNeoLight ? const Color(0xFFFFFFFF) : Colors.white), shape: BoxShape.circle)),
      ),
    );
  }
}
