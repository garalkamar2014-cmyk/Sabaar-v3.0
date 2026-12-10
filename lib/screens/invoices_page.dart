import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../cards.dart';
import '../dialogs.dart';
import '../menu.dart';
import 'search_page.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class InvoicesPage extends StatefulWidget {
  const InvoicesPage({super.key});
  @override
  State<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends State<InvoicesPage> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final day = s.filterDay;
    final lists = [s.unpaid, s.paid, s.quotes];
    final list = lists[tab];

    return Stack(children: [
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [C.teal.withOpacity(0.16), C.teal.withOpacity(0.08)],
              ),
            ),
          ),
        ),
      ),
      Column(
      children: [
        PageHeader(
          title: 'INVOICES',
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
            const MeBtn(),
          ],
        ),
        const SizedBox(height: 21),
        if (day == null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: StatTabs(
              sel: tab,
              onSel: (i) => setState(() => tab = i),
              tabs: [
                TabSpec('UNPAID', 'INVOICES', lists[0].length, C.teal, C.ink),
                TabSpec('PAID', 'INVOICES', lists[1].length, C.navy, Colors.white),
                TabSpec('OPEN', 'QUOTES', lists[2].length, C.limeBright, C.ink),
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
                          itemKey: 'inv_${list[i].id}',
                          title: list[i].quote ? 'Delete this quote?' : 'Delete this invoice?',
                          warn: 'Invoice ${list[i].code} will be permanently deleted. This cannot be undone.',
                          onDelete: () => s.deleteInvoice(list[i]),
                          child: InvoiceCard(inv: list[i], project: s.project(list[i].projectId), today: s.today),
                        ),
                      ),
                    ),
        ),
      ],
    ),
    ]);
  }
}
