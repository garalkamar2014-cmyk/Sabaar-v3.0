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
      final top = MediaQuery.of(ctx).padding.top + 64;
      return Stack(children: [
        Positioned(
          top: top,
          right: 18,
          child: ScaleTransition(
            scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
            alignment: Alignment.topRight,
            child: FadeTransition(
              opacity: a,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    width: 215,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xEB303030), borderRadius: BorderRadius.circular(28)),
                    child: Material(
                      color: Colors.transparent,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final it in items)
                          _Row(
                            item: it,
                            onTap: () {
                              Navigator.of(ctx).pop();
                              nav.push(CupertinoPageRoute(builder: (_) => it.page()));
                            },
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);
    },
  );
}

class _Row extends StatefulWidget {
  final _Item item;
  final VoidCallback onTap;
  const _Row({required this.item, required this.onTap});
  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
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
        height: 42,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: down ? C.teal.withOpacity(0.85) : Colors.transparent, borderRadius: BorderRadius.circular(18)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(widget.item.label, style: inter(14, w: FontWeight.w500, color: Colors.white)),
            const SizedBox(width: 12),
            Icon(widget.item.icon, size: 19, color: Colors.white),
          ],
        ),
      ),
    );
  }
}
