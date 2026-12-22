import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_models.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/ledger_models.dart';

Future<void> showCommandPaletteDialog(
  BuildContext context, {
  required List<JobProfitSummary> jobs,
  required List<ExpenseRecord> expenses,
  required List<UserProfile> people,
  required void Function(int navIdx, {String? jobId}) onNavigate,
  required VoidCallback onNewJob,
  required VoidCallback onNewExpense,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CommandPaletteDialog(
      jobs: jobs,
      expenses: expenses,
      people: people,
      onNavigate: onNavigate,
      onNewJob: onNewJob,
      onNewExpense: onNewExpense,
    ),
  );
}

class _CommandPaletteDialog extends StatefulWidget {
  const _CommandPaletteDialog({
    required this.jobs,
    required this.expenses,
    required this.people,
    required this.onNavigate,
    required this.onNewJob,
    required this.onNewExpense,
  });

  final List<JobProfitSummary> jobs;
  final List<ExpenseRecord> expenses;
  final List<UserProfile> people;
  final void Function(int navIdx, {String? jobId}) onNavigate;
  final VoidCallback onNewJob;
  final VoidCallback onNewExpense;

  @override
  State<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<_CommandPaletteDialog> {
  final _queryCtrl = TextEditingController();

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _queryCtrl.text.trim().toLowerCase();

    final matchedJobs = widget.jobs
        .where(
          (j) =>
              q.isEmpty ||
              j.jobCode.toLowerCase().contains(q) ||
              j.title.toLowerCase().contains(q),
        )
        .take(5)
        .toList();

    final matchedExpenses = widget.expenses
        .where(
          (e) =>
              q.isEmpty ||
              e.voucherNo.toLowerCase().contains(q) ||
              e.title.toLowerCase().contains(q),
        )
        .take(5)
        .toList();

    final matchedPeople = widget.people
        .where(
          (p) =>
              q.isEmpty ||
              p.fullName.toLowerCase().contains(q) ||
              p.staffCode.toLowerCase().contains(q) ||
              p.email.toLowerCase().contains(q),
        )
        .take(5)
        .toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: TextField(
                controller: _queryCtrl,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search jobs, vouchers, people, or jump to action (Ctrl+K)...',
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  const _SectionHeader('QUICK ACTIONS'),
                  ListTile(
                    leading: const Icon(Icons.add_task_outlined, size: 18),
                    title: const Text('New Work / Job'),
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onNewJob();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.receipt_long_outlined, size: 18),
                    title: const Text('Post Expense / Shared Investment Voucher'),
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onNewExpense();
                    },
                  ),
                  if (matchedJobs.isNotEmpty) ...[
                    const _SectionHeader('JOBS'),
                    for (final j in matchedJobs)
                      ListTile(
                        leading: const Icon(Icons.work_outline, size: 18),
                        title: Text('${j.jobCode} • ${j.title}'),
                        subtitle: Text(
                          'Rev ${j.revenue.format()} • Net ${j.netProfit.format()}',
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onNavigate(4, jobId: j.jobId);
                        },
                      ),
                  ],
                  if (matchedExpenses.isNotEmpty) ...[
                    const _SectionHeader('VOUCHERS'),
                    for (final e in matchedExpenses)
                      ListTile(
                        leading: const Icon(Icons.description_outlined, size: 18),
                        title: Text('${e.voucherNo} • ${e.title}'),
                        subtitle: Text('${e.expenseDate} • ${e.amount.format()}'),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onNavigate(5);
                        },
                      ),
                  ],
                  if (matchedPeople.isNotEmpty) ...[
                    const _SectionHeader('DIRECTORY'),
                    for (final p in matchedPeople)
                      ListTile(
                        leading: const Icon(Icons.person_outline, size: 18),
                        title: Text('${p.fullName} (${p.staffCode})'),
                        subtitle: Text('${p.role.dbValue} • ${p.email}'),
                        onTap: () {
                          Navigator.of(context).pop();
                          final nav = switch (p.role) {
                            AppRole.owner => 1,
                            AppRole.manager => 2,
                            _ => 3,
                          };
                          widget.onNavigate(nav);
                        },
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: SksColors.textMuted,
          letterSpacing: 0.7,
        ),
      ),
    );
  }
}
