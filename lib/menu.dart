import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'models.dart';
import 'screens/backup_page.dart';
import 'screens/clients_page.dart';
import 'screens/profile_page.dart';
import 'screens/settings_page.dart';
import 'screens/spaces_screen.dart';
import 'screens/trash_page.dart';
import 'theme.dart';
import 'widgets.dart';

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
      final top = MediaQuery.of(ctx).padding.top + 22;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(ctx).pop(),
        child: AnimatedBuilder(
          animation: a,
          builder: (context, _) => BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12 * a.value, sigmaY: 12 * a.value),
            child: Container(
              color: Color.fromRGBO(15, 22, 38, 0.55 * a.value),
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: EdgeInsets.only(top: top, right: 30),
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (int i = 0; i < items.length; i++)
                          _Row(
                            item: items[i],
                            anim: a,
                            index: i,
                            count: items.length,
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
            ),
          ),
        ),
      );
    },
  );
}

class _Row extends StatelessWidget {
  final _Item item;
  final Animation<double> anim;
  final int index;
  final int count;
  final VoidCallback onTap;
  const _Row({required this.item, required this.anim, required this.index, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // rows appear one after another from the top
    final start = (index * 0.09).clamp(0.0, 0.6).toDouble();
    final t = CurvedAnimation(parent: anim, curve: Interval(start, 1, curve: Curves.easeOutBack)).value;
    return Opacity(
      opacity: t.clamp(0.0, 1.0).toDouble(),
      child: Transform.translate(
        offset: Offset(0, (1 - t) * -18),
        child: Pressable(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(item.label, maxLines: 1, style: inter(16, w: FontWeight.w800, color: Colors.white)),
                const SizedBox(width: 14),
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: Icon(item.icon, size: 28, color: C.navy),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
