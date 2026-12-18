import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../extras.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';
import 'sub_page.dart';

const kExpenseCats = ['STOCK & ASSETS', 'FONTS & SOFTWARE', 'PRINTING', 'FREELANCER', 'TRAVEL', 'OTHER'];

/// Money spent on work, with what is left after it (profit) shown per project.
class ExpensesPage extends StatelessWidget {
  final String projectId; // '' = all expenses
  const ExpensesPage({super.key, this.projectId = ''});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final all = (projectId.isEmpty ? s.allExpenses.toList() : s.expensesOf(projectId))..sort((a, b) => b.date.compareTo(a.date));
    final list = all.where((e) => e.projectId.isEmpty || (s.project(e.projectId)?.spaceId == s.currentSpace)).toList();
    final now = DateTime.now();
    final month = <String, double>{};
    for (final e in list) {
      if (e.date.year == now.year && e.date.month == now.month) {
        final c = e.currency.isEmpty ? kCurrency : e.currency;
        month[c] = (month[c] ?? 0) + e.amount;
      }
    }
    final proj = projectId.isEmpty ? null : s.project(projectId);
    return SubPage(
      title: 'EXPENSES',
      sub: proj == null ? '${list.length} ${list.length == 1 ? 'EXPENSE' : 'EXPENSES'}' : proj.name.toUpperCase(),
      actions: [
        SquareBtn(
          bg: C.limeBright,
          onTap: () => showExpenseForm(context, projectId: projectId),
          child: Icon(Icons.add_rounded, size: 22, color: C.navy),
        ),
      ],
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 18),
          padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 14),
          decoration: BoxDecoration(color: C.teal, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('THIS MONTH', style: inter(9.5, w: FontWeight.w700, color: C.ink)),
            const SizedBox(height: 6),
            if (month.isEmpty)
              Text('Nothing spent yet', style: inter(15, w: FontWeight.w700, color: C.ink))
            else
              Wrap(spacing: 14, children: [
                for (final e in month.entries) Text('${money(e.value)} ${e.key}', style: inter(20, w: FontWeight.w800, color: C.ink)),
              ]),
          ]),
        ),
        const SizedBox(height: 14),
        if (list.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 30), child: EmptyState())
        else
          for (int i = 0; i < list.length; i++)
            Reveal(
              index: i,
              child: SwipeDelete(
                itemKey: 'exp_${list[i].id}',
                title: 'Delete this expense?',
                warn: 'This will permanently remove "${list[i].name}".',
                onDelete: () => s.deleteExpense(list[i]),
                child: _ExpenseCard(e: list[i]),
              ),
            ),
      ],
    );
  }
}

class _ExpenseCard extends StatelessWidget {
  final Expense e;
  const _ExpenseCard({required this.e});

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final p = e.projectId.isEmpty ? null : s.project(e.projectId);
    final cur = e.currency.isEmpty ? kCurrency : e.currency;
    return Pressable(
      scale: 0.98,
      haptic: false,
      onTap: () => showExpenseForm(context, edit: e),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 13, 14, 13),
        decoration: cardDeco(22),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(14, w: FontWeight.w700, color: C.ink)),
              const SizedBox(height: 5),
              Wrap(spacing: 6, runSpacing: 4, children: [
                Pill(dPill(e.date), bg: C.lime, fg: C.ink, size: 8.5),
                if (e.category.isNotEmpty) Pill(e.category, bg: C.tealSoft, fg: C.ink, size: 8.5),
                if (p != null) Pill(p.name.toUpperCase(), bg: C.cream, fg: C.navy, size: 8.5),
              ]),
            ]),
          ),
          const SizedBox(width: 10),
          Text('${money(e.amount)} $cur', style: inter(13, w: FontWeight.w800, color: C.ink)),
        ]),
      ),
    );
  }
}

/// Add or edit an expense. Returns after the popup closes.
Future<void> showExpenseForm(BuildContext context, {Expense? edit, String projectId = ''}) async {
  final s = context.read<AppState>();
  final name = TextEditingController(text: edit?.name ?? '');
  final amount = TextEditingController(text: edit == null ? '' : (edit.amount == edit.amount.roundToDouble() ? edit.amount.toStringAsFixed(0) : edit.amount.toString()));
  var cur = edit == null ? kCurrency : (edit.currency.isEmpty ? kCurrency : edit.currency);
  var date = edit?.date ?? DateTime.now();
  var cat = edit?.category ?? '';
  var pid = edit?.projectId ?? projectId;
  final ok = await showPopup<bool>(
    context,
    (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget chip(String t, bool on, VoidCallback f) => GestureDetector(
            onTap: f,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(color: on ? C.navy : C.popupCell, borderRadius: BorderRadius.circular(13)),
              child: Text(t, style: inter(9.5, w: FontWeight.w700, color: on ? Colors.white : C.popupInk)),
            ),
          );
      final p = pid.isEmpty ? null : s.project(pid);
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(edit == null ? 'NEW EXPENSE' : 'EDIT EXPENSE', style: inter(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        TField(controller: name, hint: 'What was it for?', clearOnFocus: false),
        const SizedBox(height: 10),
        TField(controller: amount, hint: 'Amount', keyboard: TextInputType.number, clearOnFocus: false),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in kCurrencies) chip(c, c == cur, () => set(() => cur = c)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in kExpenseCats) chip(c, c == cat, () => set(() => cat = cat == c ? '' : c)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          GestureDetector(
            onTap: () async {
              final d = await pickDate(ctx, date);
              if (d != null) set(() => date = d);
            },
            child: Pill(dPill(date), bg: C.lime, fg: C.navy, size: 11, hPad: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () async {
                final r = await showPopup<String>(
                  ctx,
                  (c2) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('PROJECT', style: inter(22, w: FontWeight.w300)),
                    const SizedBox(height: 12),
                    PBtn('NO PROJECT', () => Navigator.pop(c2, '')),
                    for (final x in s.projects) ...[const SizedBox(height: 6), PBtn(x.name.toUpperCase(), () => Navigator.pop(c2, x.id))],
                  ]),
                );
                if (r != null) set(() => pid = r);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: C.popupCell, borderRadius: BorderRadius.circular(14)),
                child: Text(p == null ? 'NO PROJECT' : p.name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(10, w: FontWeight.w700, color: C.popupInk)),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: PBtn('CANCEL', () => Navigator.pop(ctx, false))),
          const SizedBox(width: 8),
          Expanded(child: PBtn('SAVE', () => Navigator.pop(ctx, true), primary: true)),
        ]),
      ]);
    }),
  );
  if (ok != true) return;
  final v = double.tryParse(amount.text.replaceAll(',', '').trim()) ?? 0;
  if (v <= 0 || name.text.trim().isEmpty) return;
  if (edit == null) {
    s.addExpense(projectId: pid, name: name.text.trim(), amount: v, currency: cur, date: date, category: cat);
  } else {
    edit
      ..name = name.text.trim()
      ..amount = v
      ..currency = cur == kCurrency ? '' : cur
      ..date = date
      ..category = cat
      ..projectId = pid;
    s.touch();
  }
}
