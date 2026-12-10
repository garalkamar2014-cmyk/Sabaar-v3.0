import 'dart:ui';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'models.dart';
import 'screens/backup_page.dart';
import 'screens/clients_page.dart';
import 'screens/profile_page.dart';
import 'screens/reports_page.dart';
import 'screens/settings_page.dart';
import 'screens/spaces_screen.dart';
import 'screens/trash_page.dart';
import 'theme.dart';
import 'widgets.dart';
import 'l10n.dart';

/// Avatar button that opens the drop-down menu.
class MeBtn extends StatelessWidget {
  const MeBtn({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return AvatarBtn(name: s.profile.name, photo: s.profile.photo, onTap: () => showAvatarMenu(context));
  }
}

class _Item {
  final String label;
  final IconData icon;
  final Widget Function() page;
  const _Item(this.label, this.icon, this.page);
}

Future<void> showAvatarMenu(BuildContext context) {
  tick();
  final nav = Navigator.of(context);
  final items = <_Item>[
    _Item('SWITCH SPACES', Icons.public_rounded, () => const SpacesScreen()),
    _Item('PROFILE', Icons.person_rounded, () => const ProfilePage()),
    _Item('CLIENTS', Icons.groups_rounded, () => const ClientsPage()),
    _Item('REPORTS', Icons.bar_chart_rounded, () => const ReportsPage()),
    _Item('SETTINGS', Icons.settings_rounded, () => const SettingsPage()),
    _Item('TRASH', Icons.delete_rounded, () => const TrashPage()),
    _Item('BACKUP', Icons.cloud_upload_rounded, () => const BackupPage()),
  ];
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'menu',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, a, b) {
      final top = MediaQuery.of(ctx).padding.top + 62;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(ctx).pop(),
        child: AnimatedBuilder(
          animation: a,
          builder: (context, _) => Container(
            color: Color.fromRGBO(15, 22, 38, 0.18 * a.value),
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: EdgeInsetsDirectional.only(top: top, end: 18),
                child: Transform.scale(
                  scale: 0.9 + 0.1 * Curves.easeOutBack.transform(a.value.clamp(0.0, 1.0).toDouble()),
                  alignment: AlignmentDirectional.topEnd,
                  child: Opacity(
                    opacity: a.value.clamp(0.0, 1.0).toDouble(),
                    child: undark(ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          width: 188,
                          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xE6232A36),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white.withOpacity(0.08)),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (int i = 0; i < items.length; i++)
                                  _Row(
                                    item: items[i],
                                    anim: a,
                                    index: i,
                                    onTap: () {
                                      Navigator.of(ctx).pop();
                                      nav.push(CupertinoPageRoute(builder: (_) => items[i].page()));
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Row extends StatefulWidget {
  final _Item item;
  final Animation<double> anim;
  final int index;
  final VoidCallback onTap;
  const _Row({required this.item, required this.anim, required this.index, required this.onTap});
  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool down = false;

  @override
  Widget build(BuildContext context) {
    // rows appear one after another from the top
    final start = (widget.index * 0.08).clamp(0.0, 0.5).toDouble();
    final t = CurvedAnimation(parent: widget.anim, curve: Interval(start, 1, curve: Curves.easeOut)).value;
    return Opacity(
      opacity: t.clamp(0.0, 1.0).toDouble(),
      child: Transform.translate(
        offset: Offset(0, (1 - t) * -10),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => down = true),
          onTapCancel: () => setState(() => down = false),
          onTapUp: (_) => setState(() => down = false),
          onTap: () {
            tick();
            widget.onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(color: down ? C.teal.withOpacity(0.9) : Colors.transparent, borderRadius: BorderRadius.circular(17)),
            child: Row(
              children: [
                Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                  child: Icon(widget.item.icon, size: 15, color: C.navy),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(widget.item.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(12.5, w: FontWeight.w700, color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
