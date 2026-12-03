import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../nav.dart';
import '../theme.dart';
import '../widgets.dart';
import 'dashboard_page.dart';
import 'invoices_page.dart';
import 'projects_page.dart';

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: AppBackground(
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                color: s.tab == 2 ? C.lime.withOpacity(0.16) : Colors.transparent,
              ),
            ),
            Positioned.fill(
              child: IndexedStack(
                index: s.tab,
                children: const [DashboardPage(), ProjectsPage(), InvoicesPage()],
              ),
            ),
            Positioned.fill(child: NavLayer(index: s.tab, onTab: s.setTab)),
          ],
        ),
      ),
    );
  }
}
