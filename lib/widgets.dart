import 'dart:math' as math;
import 'dart:ui';
import 'dart:typed_data';
import 'package:flutter/material.dart' hide Text;
import 'logo_path.dart';
import 'theme.dart';
import 'l10n.dart';

// ───────────────────────── Press feedback ─────────────────────────
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = 0.95, this.haptic = true});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final active = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: active ? (_) => setState(() => _down = true) : null,
      onTapCancel: active ? () => setState(() => _down = false) : null,
      onTapUp: active ? (_) => setState(() => _down = false) : null,
      onTap: active
          ? () {
              if (widget.haptic) tick();
              widget.onTap!();
            }
          : null,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Fades and slides a list item in. Give each item an increasing [index].
class Reveal extends StatefulWidget {
  final Widget child;
  final int index;
  const Reveal({super.key, required this.child, this.index = 0});
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  @override
  void initState() {
    super.initState();
    final i = widget.index > 8 ? 8 : widget.index;
    Future.delayed(Duration(milliseconds: 30 + i * 50), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(a), child: widget.child),
    );
  }
}

/// Number that counts up from zero.
class CountUp extends StatelessWidget {
  final num value;
  final TextStyle style;
  final bool asMoney;
  const CountUp(this.value, {super.key, required this.style, this.asMoney = false});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text(asMoney ? money(v) : v.round().toString(), style: style),
      );
}

// ───────────────────────── Background ─────────────────────────
class AppBackground extends StatelessWidget {
  final Widget child;
  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: C.bg)),
        Positioned.fill(
          child: ValueListenableBuilder<int>(
            valueListenable: kWallpaper,
            builder: (_, n, __) {
              if (n > 0 && !kDark) {
                return Image.asset(wallpaperAsset(n), fit: BoxFit.cover, alignment: Alignment.bottomCenter, gaplessPlayback: true, cacheWidth: 1080);
              }
              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.65, 0.15),
                    radius: 0.8,
                    colors: [C.blobB.withOpacity(0.33), C.blobB.withOpacity(0)],
                  ),
                ),
              );
            },
          ),
        ),
        child,
      ],
    );
  }
}

// ───────────────────────── Pill ─────────────────────────
class Pill extends StatelessWidget {
  final String text;
  final Color? bg;
  final Color fg;
  final double size;
  final double hPad;
  const Pill(this.text, {super.key, this.bg, this.fg = Colors.white, this.size = 9, this.hPad = 12});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 3.5),
        decoration: BoxDecoration(color: bg ?? C.navy, borderRadius: BorderRadius.circular(30)),
        child: Text(text, style: inter(size, w: FontWeight.w700, color: fg, ls: 0.2)),
      );
}

// ───────────────────────── Glass ─────────────────────────
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsets padding;
  const Glass({super.key, required this.child, this.radius = 33, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [BoxShadow(color: C.sh(0x14), blurRadius: 22, offset: const Offset(0, 8))],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x99FFFFFF), Color(0x40FFFFFF)],
              ),
              border: Border.all(color: const Color(0xB3FFFFFF), width: 1),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Buttons ─────────────────────────
class ArrowBtn extends StatelessWidget {
  final Color? bg;
  final double size;
  final double? width;
  final IconData icon;
  final VoidCallback? onTap;
  const ArrowBtn({
    super.key,
    this.bg,
    this.size = 22,
    this.width,
    this.icon = Icons.north_east_rounded,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          width: width ?? size,
          height: size,
          decoration: BoxDecoration(color: bg ?? C.teal, borderRadius: BorderRadius.circular(size * 0.36)),
          child: Transform.flip(
            flipX: Directionality.of(context) == TextDirection.rtl,
            child: Icon(icon, size: size * 0.62, color: C.navy),
          ),
        ),
      );
}

class SquareBtn extends StatelessWidget {
  final Widget child;
  final Color? bg;
  final VoidCallback? onTap;
  const SquareBtn({super.key, required this.child, this.bg, this.onTap});

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg ?? C.cream,
            borderRadius: BorderRadius.circular(13),
            boxShadow: [BoxShadow(color: C.sh(0x26), blurRadius: 5, offset: const Offset(0, 2))],
          ),
          child: child,
        ),
      );
}

class CalBtn extends StatelessWidget {
  final VoidCallback onTap;
  final bool active;
  const CalBtn({super.key, required this.onTap, this.active = false});
  @override
  Widget build(BuildContext context) => SquareBtn(
        onTap: onTap,
        bg: active ? C.teal : C.cream,
        child: Icon(active ? Icons.today_rounded : Icons.calendar_month_rounded, size: 20, color: C.navy),
      );
}

class AvatarBtn extends StatelessWidget {
  final VoidCallback onTap;
  final String name;
  final Uint8List? photo;
  const AvatarBtn({super.key, required this.onTap, required this.name, this.photo});
  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    var ini = parts.map((e) => e.isEmpty ? '' : e[0]).take(2).join().toUpperCase();
    if (ini.isEmpty) ini = 'S';
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: C.navy,
          borderRadius: BorderRadius.circular(13),
          boxShadow: [BoxShadow(color: C.sh(0x26), blurRadius: 5, offset: const Offset(0, 2))],
        ),
        child: photo != null
            ? undark(Image.memory(photo!, width: 36, height: 36, fit: BoxFit.cover, gaplessPlayback: true))
            : Text(ini, style: inter(12, w: FontWeight.w800, color: C.cream)),
      ),
    );
  }
}

class ActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color bg;
  final Color fg;
  final Color? iconColor;
  const ActionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.bg = const Color(0xD6D6D9DB),
    this.fg = C.ink,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 46,
            padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 0),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(17)),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(label, textAlign: TextAlign.end, style: inter(9, w: FontWeight.w700, color: fg, h: 1.2)),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [BoxShadow(color: C.sh(0x26), blurRadius: 4, offset: const Offset(0, 2))],
                  ),
                  child: Icon(icon, size: 16, color: iconColor ?? C.navy),
                ),
              ],
            ),
          ),
        ),
      );
}

// ───────────────────────── Fields ─────────────────────────
class TField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged;
  /// Single-line fields that already hold text are emptied the first time they are tapped.
  final bool? clearOnFocus;
  const TField({
    super.key,
    required this.controller,
    this.hint = '',
    this.maxLines = 1,
    this.keyboard,
    this.onChanged,
    this.clearOnFocus,
  });

  @override
  State<TField> createState() => _TFieldState();
}

class _TFieldState extends State<TField> {
  final FocusNode _focus = FocusNode();
  bool _cleared = false;
  String _old = '';

  bool get _clear => widget.clearOnFocus ?? widget.maxLines == 1;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus && !_cleared && _clear && widget.controller.text.isNotEmpty) {
        _cleared = true;
        _old = widget.controller.text;
        widget.controller.clear();
        widget.onChanged?.call('');
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phone = widget.keyboard == TextInputType.phone;
    return TextField(
      controller: widget.controller,
      focusNode: _focus,
      maxLines: widget.maxLines,
      keyboardType: widget.keyboard,
      onChanged: widget.onChanged,
      cursorColor: C.navy,
      // phone numbers always read left-to-right, in both languages
      textDirection: phone ? TextDirection.ltr : null,
      textAlign: phone ? TextAlign.left : TextAlign.start,
      style: inter(13, w: FontWeight.w500),
      decoration: InputDecoration(
        hintText: _old.isNotEmpty ? _old : tr(widget.hint),
        hintTextDirection: phone ? TextDirection.ltr : null,
        hintStyle: inter(13, color: C.navy.withOpacity(0.4)),
        isDense: true,
        filled: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: C.navy.withOpacity(0.35), width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: C.navy.withOpacity(0.75), width: 1.2),
        ),
      ),
    );
  }
}

// ───────────────────────── Logo ─────────────────────────
class Cactus extends StatelessWidget {
  final double size;
  final Color? color;
  final Color? dot; // kept for old calls; the dots are real holes now
  final Gradient? gradient;
  const Cactus({super.key, required this.size, this.color, this.dot, this.gradient});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size), painter: _CactusPainter(color ?? C.navy, gradient));
}

class _CactusPainter extends CustomPainter {
  final Color color;
  final Gradient? gradient;
  _CactusPainter(this.color, this.gradient);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    if (gradient != null) {
      p.shader = gradient!.createShader(Offset.zero & size);
    } else {
      p.color = color;
    }
    canvas.save();
    canvas.scale(size.width / 24);
    canvas.drawPath(kCactus, p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CactusPainter o) => o.color != color || o.gradient != gradient;
}

// ───────────────────────── Donut ─────────────────────────
class Donut extends StatelessWidget {
  final double size;
  final double stroke;
  final double value;
  final Color track;
  final Color fill;
  final Widget? child;
  const Donut({
    super.key,
    required this.size,
    required this.stroke,
    required this.value,
    required this.track,
    required this.fill,
    this.child,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => CustomPaint(size: Size(size, size), painter: _DonutPainter(v, stroke, track, fill)),
            ),
            if (child != null) child!,
          ],
        ),
      );
}

class _DonutPainter extends CustomPainter {
  final double v;
  final double stroke;
  final Color track;
  final Color fill;
  _DonutPainter(this.v, this.stroke, this.track, this.fill);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(stroke / 2, stroke / 2) & Size(size.width - stroke, size.height - stroke);
    final tp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, tp);
    final fp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = fill;
    if (v <= 0) {
      canvas.drawArc(rect, -math.pi / 2, 0.001, false, fp);
    } else {
      final sweep = math.pi * 2 * v.clamp(0.0, 1.0);
      canvas.drawArc(rect, -math.pi / 4 - v.clamp(0.0, 1.0) * math.pi, sweep, false, fp);
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter o) => o.v != v || o.track != track || o.fill != fill;
}

// ───────────────────────── Progress bar ─────────────────────────
class ProgressBar extends StatelessWidget {
  final double value;
  const ProgressBar(this.value, {super.key});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => LayoutBuilder(builder: (c, cs) {
          final fw = math.max(27.0, cs.maxWidth * v);
          return Container(
            height: 27,
            decoration: BoxDecoration(color: const Color(0xFFFBFCF3), borderRadius: BorderRadius.circular(14)),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: fw,
                height: 27,
                alignment: v < 0.15 ? Alignment.center : AlignmentDirectional.centerEnd,
                padding: EdgeInsetsDirectional.only(end: v < 0.15 ? 0 : 12),
                decoration: BoxDecoration(color: C.teal, borderRadius: BorderRadius.circular(14)),
                child: Text('${(v * 100).round()}%', style: inter(9, w: FontWeight.w800, color: C.ink)),
              ),
            ),
          );
        }),
      );
}

// ───────────────────────── Header ─────────────────────────
class PageHeader extends StatelessWidget {
  final String title;
  final String? sub;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? backdrop;
  final DateTime? date;
  const PageHeader({super.key, required this.title, this.sub, this.leading, this.actions = const [], this.backdrop, this.date});

  @override
  Widget build(BuildContext context) {
    final now = date ?? DateTime.now();
    final top = MediaQuery.of(context).padding.top;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(24, top + 28, 24, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (sub != null)
                  Text(sub!, style: inter(10, w: FontWeight.w500, color: C.navy))
                else
                  Text.rich(TextSpan(
                    style: inter(11.5, w: FontWeight.w300),
                    children: [
                      TextSpan(text: '${monthShort[now.month - 1]} '),
                      TextSpan(text: '${now.day}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      TextSpan(text: ', ${now.year}'),
                    ],
                  )),
                Text(title, style: inter(30, w: FontWeight.w800, ls: -0.6, h: 1.12)),
              ],
            ),
          ),
          for (int i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            actions[i],
          ],
        ],
      ),
    );
  }
}

// ───────────────────────── Stat tabs ─────────────────────────
class TabSpec {
  final String a;
  final String b;
  final int n;
  final Color badge;
  final Color badgeFg;
  const TabSpec(this.a, this.b, this.n, this.badge, this.badgeFg);
}

class StatTabs extends StatelessWidget {
  final List<TabSpec> tabs;
  final int sel;
  final ValueChanged<int> onSel;
  const StatTabs({super.key, required this.tabs, required this.sel, required this.onSel});

  Widget _tab(int i) {
    final t = tabs[i];
    final on = i == sel;
    return Pressable(
      onTap: () => onSel(i),
      scale: 0.97,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 49,
        padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 9, 0),
        decoration: BoxDecoration(
          color: on ? C.tabSel : C.tabUnsel,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  tr('${t.a}\n${t.b}'),
                  textAlign: TextAlign.end,
                  style: inter(8.5, w: FontWeight.w700, color: on ? C.ink : C.ink.withOpacity(0.5), h: 1.25),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 27,
              height: 25,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? t.badge : t.badge.withOpacity(0.55),
                borderRadius: BorderRadius.circular(9),
              ),
              child: FittedBox(
                child: Text('${t.n}', style: inter(17, w: FontWeight.w800, color: on ? t.badgeFg : t.badgeFg.withOpacity(0.7))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (int i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 13),
            Expanded(child: _tab(i)),
          ],
        ],
      );
}

// ───────────────────────── Empty state ─────────────────────────
class EmptyState extends StatefulWidget {
  const EmptyState({super.key});
  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _c,
              builder: (_, child) => Transform.translate(offset: Offset(0, -7 * Curves.easeInOut.transform(_c.value)), child: child),
              child: Cactus(
                size: 123,
                dot: C.bg,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFADB5BE), Color(0xFFC4C9C2)],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text('NOTHING HERE', style: inter(14, w: FontWeight.w700, color: C.ink)),
          ],
        ),
      );
}

// ───────────────────────── Liquid glass ─────────────────────────
/// A frosted, refracting-looking pane in the style of the new iOS "liquid glass":
/// blurred and slightly saturated backdrop, a soft tint, a bright specular rim
/// that fades around the edge, and a thin inner highlight.
class LiquidGlass extends StatelessWidget {
  final Widget? child;
  final double radius;
  final Color tint;
  final double opacity; // strength of the tint (0..1)
  final double blur;
  final bool shadow;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  const LiquidGlass({
    super.key,
    this.child,
    this.radius = 28,
    this.tint = Colors.white,
    this.opacity = 0.10,
    this.blur = 9,
    this.shadow = true,
    this.width,
    this.height,
    this.padding,
  });

  static ColorFilter get _sat => const ColorFilter.matrix(<double>[
        1.55, -0.28, -0.05, 0, 0, //
        -0.12, 1.45, -0.05, 0, 0,
        -0.12, -0.28, 1.62, 0, 0,
        0, 0, 0, 1, 0,
      ]);

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: shadow
            ? [
                BoxShadow(color: Colors.black.withOpacity(0.13), blurRadius: 26, spreadRadius: -2, offset: const Offset(0, 10)),
                BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.compose(outer: _sat, inner: ImageFilter.blur(sigmaX: blur, sigmaY: blur)),
          child: CustomPaint(
            painter: _GlassPainter(radius, tint, opacity),
            child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
          ),
        ),
      ),
    );
  }
}

class _GlassPainter extends CustomPainter {
  final double radius;
  final Color tint;
  final double opacity;
  _GlassPainter(this.radius, this.tint, this.opacity);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rad = math.min(radius, size.shortestSide / 2);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(rad));
    final bevel = math.min(size.shortestSide * 0.2, 13.0); // width of the lens-like edge

    // 1. almost clear body with a whisper of tint
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tint.withOpacity(opacity * 0.9), tint.withOpacity(opacity * 0.45), tint.withOpacity(opacity * 0.75)],
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipRRect(rr);

    // 2. the thick edge: light gathers in a soft band just inside the border,
    //    strongest top-left and bottom-right like a lens
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bevel * 2
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, bevel * 0.45)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withOpacity(0.70), Colors.white.withOpacity(0.10), Colors.white.withOpacity(0.06), Colors.white.withOpacity(0.55)],
          stops: const [0, 0.35, 0.62, 1],
        ).createShader(rect),
    );

    // 3. a thin dark seam just inside the band, which makes the edge read as thick glass
    canvas.drawRRect(
      rr.deflate(bevel * 0.85),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.black.withOpacity(0.0), Colors.black.withOpacity(0.07), Colors.black.withOpacity(0.0)],
        ).createShader(rect),
    );

    // 4. faint colour fringes where the glass bends light
    canvas.drawRRect(
      rr.deflate(bevel * 0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2)
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [const Color(0xFFFFB3D9).withOpacity(0.55), Colors.transparent, const Color(0xFF9EC9FF).withOpacity(0.55)],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );

    // 5. broad soft sheen across the upper half
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: const Alignment(0, 0.2),
          colors: [Colors.white.withOpacity(0.16), Colors.white.withOpacity(0)],
        ).createShader(rect),
    );
    canvas.restore();

    // 6. crisp outer rim
    canvas.drawRRect(
      rr.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withOpacity(0.95), Colors.white.withOpacity(0.30), Colors.white.withOpacity(0.22), Colors.white.withOpacity(0.85)],
          stops: const [0, 0.3, 0.7, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _GlassPainter o) => o.radius != radius || o.tint != tint || o.opacity != opacity;
}
