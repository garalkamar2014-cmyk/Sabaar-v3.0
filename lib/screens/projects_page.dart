import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../cards.dart';
import '../dialogs.dart';
import '../menu.dart';
import 'search_page.dart';
import '../ai_panel.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class ProjectsPage extends StatefulWidget {
  const ProjectsPage({super.key});
  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final day = s.filterDay;
    final lists = [s.byStatus(PStatus.active), s.byStatus(PStatus.hold), s.byStatus(PStatus.done)];
    final list = lists[tab];

    return Column(
      children: [
        PageHeader(
          title: 'PROJECTS',
          date: day,
          actions: [
            CalBtn(
              active: day != null,
              onTap: () {
                if (day != null) {
                  s.setFilterDay(null);
                } else {
                  showCalendarPopup(context);
                }
              },
            ),
            const SearchBtn(),
            const VoiceBtn(),
            const MeBtn(),
          ],
        ),
        const SizedBox(height: 21),
        if (day == null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 19),
            child: StatTabs(
              sel: tab,
              onSel: (i) => setState(() => tab = i),
              tabs: [
                TabSpec('ACTIVE', 'PROJECTS', lists[0].length, C.teal, C.ink),
                TabSpec('ON HOLD', 'PROJECTS', lists[1].length, const Color(0xFF9CCB3B), C.ink),
                TabSpec('COMPLETED', 'PROJECTS', lists[2].length, C.navy, Colors.white),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Expanded(
          child: day != null
              ? DayView(day: day)
              : list.isEmpty
                  ? const EmptyState()
                  : ListView.builder(
                      padding: const EdgeInsetsDirectional.fromSTEB(0, 0, 0, 170),
                      itemCount: list.length,
                      itemBuilder: (_, i) => Reveal(
                        index: i,
                        child: SwipeDelete(
                          itemKey: 'proj_${list[i].id}',
                          title: 'Move to trash?',
                          warn: '"${list[i].name}" moves to the Trash and is deleted for good after $kTrashDays days.',
                          onDelete: () => s.deleteProject(list[i].id),
                          child: ProjectCard(p: list[i], pending: s.pendingOf(list[i].id), today: s.today),
                        ),
                      ),
                    ),
        ),
      ],
    );
  }
}
