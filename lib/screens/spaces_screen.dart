import 'dart:math' as math;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../menu.dart';
import '../models.dart';
import '../nav.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

class SpacesScreen extends StatelessWidget {
  const SpacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: AppBackground(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.only(bottom: 190),
              children: [
                PageHeader(
                  title: 'SPACES',
                  sub: s.profile.name.toUpperCase(),
                  backdrop: const SizedBox(width: 92, height: 92, child: CustomPaint(painter: _PlanetPainter())),
                  actions: const [MeBtn()],
                ),
                const SizedBox(height: 20),
                for (final sp in s.spaces)
                  Reveal(
                    index: s.spaces.indexOf(sp),
                    child: SwipeDelete(
                    itemKey: 'space_${sp.id}',
                    radius: 33,
                    enabled: s.spaces.length > 1,
                    blockedMessage: 'You need at least one space.',
                    title: 'Delete this space?',
                    warn:
                        'This will permanently delete "${sp.name}" with all of its projects, tasks, notes and invoices. This cannot be undone.',
                    onDelete: () => s.deleteSpace(sp),
                    child: _SpaceCard(space: sp, current: sp.id == s.currentSpace, s: s),
                  )),
              ],
            ),
            Positioned.fill(child: NavLayer(index: -1, spacesMode: true)),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int n;
  const _Stat(this.label, this.n);

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('TOTAL\n$label', textAlign: TextAlign.end, style: inter(7.5, w: FontWeight.w700, color: C.ink, h: 1.15)),
          const SizedBox(width: 5),
          Container(
            constraints: const BoxConstraints(minWidth: 22),
            height: 18,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(8)),
            child: Text('$n', style: inter(12, w: FontWeight.w700, color: C.limeText)),
          ),
        ],
      );
}

class _SpaceCard extends StatelessWidget {
  final Space space;
  final bool current;
  final AppState s;
  const _SpaceCard({required this.space, required this.current, required this.s});

  @override
  Widget build(BuildContext context) {
    final dark = space.color.computeLuminance() < 0.15;
    final mine = s.allProjects.where((p) => p.spaceId == space.id && !p.trashed).toList();
    final projects = mine.length;
    final tasks = mine.fold<int>(0, (a, p) => a + p.tasks.length);
    final invoices = s.allInvoices.where((i) => i.spaceId == space.id).length;
    return Pressable(
      scale: 0.98,
      onTap: () {
        s.switchSpace(space.id);
        s.setTab(0);
        Navigator.of(context).popUntil((r) => r.isFirst);
      },
      onLongPress: () => showThemePicker(context, space),
      child: Container(
        height: 106,
        padding: const EdgeInsets.all(13),
        decoration: cardDeco(33).copyWith(
          border: current ? Border.all(color: C.navy.withOpacity(0.35), width: 1.5) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 111,
              height: 79,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: space.color, borderRadius: BorderRadius.circular(25)),
              child: Cactus(size: 32, color: dark ? Colors.white : space.palette.navy, dot: space.color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(space.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(19, w: FontWeight.w700, color: C.ink, ls: -0.3)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFF2A3F5C), borderRadius: BorderRadius.circular(20)),
                    child: Text(space.user, maxLines: 1, style: inter(9.5, w: FontWeight.w500, color: Colors.white)),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(children: [
                      _Stat('PROJECTS', projects),
                      const SizedBox(width: 10),
                      _Stat('TASKS', tasks),
                      const SizedBox(width: 10),
                      _Stat('INVOICES', invoices),
                    ]),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanetPainter extends CustomPainter {
  const _PlanetPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final col = const Color(0xFFCBD4D6).withOpacity(0.85);
    final fill = Paint()..color = col;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = col;
    final c = Offset(size.width / 2, size.height / 2);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-math.pi / 6);
    final ringRect = Rect.fromCenter(center: Offset.zero, width: size.width * 1.05, height: size.height * 0.36);
    canvas.drawOval(ringRect, ring);
    canvas.drawCircle(Offset.zero, size.width * 0.34, fill);
    canvas.drawArc(ringRect, 0, math.pi, false, ring);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
