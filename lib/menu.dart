import 'dart:ui';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'models.dart';
import 'screens/backup_page.dart';
import 'screens/clients_page.dart';
import 'screens/documents_page.dart';
import 'screens/expenses_page.dart';
import 'screens/weekly_page.dart';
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
    _Item('WEEKLY PLAN', Icons.event_note_rounded, () => const WeeklyPage()),
    _Item('REPORTS', Icons.bar_chart_rounded, () => const ReportsPage()),
    _Item('EXPENSES', Icons.payments_rounded, () => const ExpensesPage()),
    _Item('DOCUMENTS', Icons.description_rounded, () => const DocsPage()),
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
            color: kNeo ? Colors.black.withOpacity((kNeoLight ? 0.22 : 0.5) * a.value) : Color.fromRGBO(15, 22, 38, 0.18 * a.value),
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: EdgeInsetsDirectional.only(top: top, end: 18),
                child: Transform.scale(
                  scale: 0.9 + 0.1 * Curves.easeOutBack.transform(a.value.clamp(0.0, 1.0).toDouble()),
                  alignment: AlignmentDirectional.topEnd,
                  child: undark(SizedBox(
                      width: kNeo ? 244 : 196,
                      child: kNeo
                          ? Container(
                              padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
                              decoration: BoxDecoration(
                                color: C.popup,
                                borderRadius: BorderRadius.circular(36),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(kNeoLight ? 0.16 : 0.5), blurRadius: 40, offset: const Offset(0, 18))],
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
                            )
                          : LiquidGlass(
                        radius: 28,
                        tint: const Color(0xFF1B2433),
                        opacity: 0.38,
                        blur: 14,
                        padding: const EdgeInsets.all(7),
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
                  )),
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
          child: kNeo
              ? AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  height: 52,
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 14, 0),
                  decoration: BoxDecoration(color: down ? C.popupCell : Colors.transparent, borderRadius: BorderRadius.circular(26)),
                  child: Row(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: down ? C.limeBright : C.popupCell, shape: BoxShape.circle),
                      child: Icon(widget.item.icon, size: 18, color: down ? const Color(0xFF15161A) : C.popupInk),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Text(widget.item.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(16, w: FontWeight.w300, color: C.popupInk))),
                    Icon(Icons.north_east_rounded, size: 15, color: C.muted),
                  ]),
                )
              : AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(color: down ? Colors.white.withOpacity(0.22) : Colors.transparent, borderRadius: BorderRadius.circular(19)),
            child: Row(
              children: [
                Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withOpacity(0.95), Colors.white.withOpacity(0.7)]),
                    borderRadius: BorderRadius.circular(10),
                  ),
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
