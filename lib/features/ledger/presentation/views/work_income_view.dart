import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_models.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../data/csv_export_stub.dart'
    if (dart.library.js_interop) '../../data/csv_export_web.dart';
import '../../domain/ledger_models.dart';
import '../../../workforce/domain/workforce_models.dart';
import '../../../workforce/presentation/widgets/password_edit_dialog.dart';
import '../../../workforce/presentation/workforce_providers.dart';
import '../ledger_providers.dart';
import '../widgets/attribution_chip.dart';
import '../widgets/expense_dialogs.dart';
import '../widgets/job_dialogs.dart';
import '../widgets/work_bite_cards.dart';

class WorkIncomeView extends ConsumerStatefulWidget {
  const WorkIncomeView({
    super.key,
    required this.isManager,
    this.initialSelectedJobId,
  });

  final bool isManager;
  final String? initialSelectedJobId;

  @override
  ConsumerState<WorkIncomeView> createState() => _WorkIncomeViewState();
}

class _WorkIncomeViewState extends ConsumerState<WorkIncomeView> {
  final _searchCtrl = TextEditingController();
  String _statusFilter = 'all';
  String? _selectedJobId;
  bool _biteView = true;

  @override
  void initState() {
    super.initState();
    _selectedJobId = widget.initialSelectedJobId;
  }

  @override
  void didUpdateWidget(covariant WorkIncomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSelectedJobId != null &&
        widget.initialSelectedJobId != oldWidget.initialSelectedJobId) {
      _selectedJobId = widget.initialSelectedJobId;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportCsv(List<JobProfitSummary> jobs) async {
    final csv = buildJobsCsv(jobs);
    final downloaded = await downloadCsvFile(
      'sks_jobs_ledger_${DateTime.now().millisecondsSinceEpoch}.csv',
      csv,
    );
    if (!mounted) return;
    if (downloaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jobs & Profit CSV exported.')),
      );
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Jobs CSV Export'),
        content: SizedBox(
          width: 480,
          height: 260,
          child: SingleChildScrollView(
            child: SelectableText(
              csv,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final jobsAsync = ref.watch(jobsProvider);
    final agingAsync = ref.watch(receivableAgingProvider);
    final wallets = ref.watch(walletsProvider).asData?.value ?? const <WalletBalance>[];
    final people =
        ref.watch(directoryProfilesProvider(null)).asData?.value ?? const <UserProfile>[];
    final pnl = ref.watch(companyPnlProvider).asData?.value ?? CompanyPnlSummary.empty;
    final owners =
        ref.watch(ownerPositionsProvider).asData?.value ?? const <OwnerPosition>[];
    final allExpenses =
        ref.watch(expensesProvider).asData?.value ?? const <ExpenseRecord>[];
    final staff =
        ref.watch(staffFinancialsProvider).asData?.value ?? const <StaffFinancialSummary>[];

    final allJobs = jobsAsync.asData?.value ?? const <JobProfitSummary>[];
    final agingByJob = <String, ReceivableAgingItem>{
      for (final a in agingAsync.asData?.value ?? const <ReceivableAgingItem>[])
        a.jobId: a,
    };

    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = allJobs.where((j) {
      if (_statusFilter != 'all' && j.status != _statusFilter) return false;
      if (query.isNotEmpty &&
          !j.jobCode.toLowerCase().contains(query) &&
          !j.title.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    final selectedJob = filtered.isEmpty
        ? null
        : filtered.firstWhere(
            (j) => j.jobId == _selectedJobId,
            orElse: () => filtered.first,
          );

    return Column(
      children: [
        _Toolbar(
          searchCtrl: _searchCtrl,
          statusFilter: _statusFilter,
          biteView: _biteView,
          onSearchChanged: (_) => setState(() {}),
          onStatusChanged: (v) => setState(() => _statusFilter = v),
          onToggleView: (v) => setState(() => _biteView = v),
          onNewJob: () => showCreateJobDialog(context, ref),
          onExportCsv: () => _exportCsv(filtered),
        ),
        const Divider(height: 1),
        TallyKhataWorkConnectionBar(
          jobs: allJobs,
          pnl: pnl,
          staff: staff,
        ),
        if (jobsAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 900;
              if (filtered.isEmpty && !jobsAsync.isLoading) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('No work / jobs matching the current filter.'),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () => showCreateJobDialog(context, ref),
                        icon: const Icon(Icons.add_task_outlined, size: 16),
                        label: const Text('Create First Job'),
                      ),
                    ],
                  ),
                );
              }

              if (isDesktop) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: _biteView
                              ? WorkBiteGrid(
                                  jobs: filtered,
                                  agingByJob: agingByJob,
                                  selectedJobId: selectedJob?.jobId,
                                  onSelect: (j) =>
                                      setState(() => _selectedJobId = j.jobId),
                                  onAddInvest: (j) => showCreateExpenseDialog(
                                    context,
                                    ref,
                                    isManager: widget.isManager,
                                    presetJobId: j.jobId,
                                  ),
                                  onCollect: (j) => showRecordCollectionDialog(
                                    context,
                                    ref,
                                    job: j,
                                    wallets: wallets,
                                  ),
                                  onAddBill: (j) => showAddJobBillDialog(
                                    context,
                                    ref,
                                    job: j,
                                    people: people,
                                  ),
                                )
                              : _JobsDataTable(
                                  jobs: filtered,
                                  agingByJob: agingByJob,
                                  selectedJobId: selectedJob?.jobId,
                                  onSelect: (j) =>
                                      setState(() => _selectedJobId = j.jobId),
                                ),
                        ),
                      ),
                    ),
                    if (selectedJob != null)
                      Container(
                        width: 390,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          border: Border(
                            left: BorderSide(color: Theme.of(context).dividerColor),
                          ),
                        ),
                        child: _JobDetailPanel(
                          job: selectedJob,
                          aging: agingByJob[selectedJob.jobId],
                          expenses: allExpenses
                              .where((e) => e.jobId == selectedJob.jobId)
                              .toList(),
                          wallets: wallets,
                          people: people,
                          pnl: pnl,
                          owners: owners,
                          isManager: widget.isManager,
                        ),
                      ),
                  ],
                );
              }

              void openMobileSheet(JobProfitSummary job) {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (ctx) => DraggableScrollableSheet(
                    initialChildSize: 0.85,
                    minChildSize: 0.5,
                    maxChildSize: 0.95,
                    expand: false,
                    builder: (_, ctrl) => _JobDetailPanel(
                      job: job,
                      aging: agingByJob[job.jobId],
                      expenses: allExpenses
                          .where((e) => e.jobId == job.jobId)
                          .toList(),
                      wallets: wallets,
                      people: people,
                      pnl: pnl,
                      owners: owners,
                      isManager: widget.isManager,
                      scrollController: ctrl,
                    ),
                  ),
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: _biteView
                    ? WorkBiteGrid(
                        jobs: filtered,
                        agingByJob: agingByJob,
                        selectedJobId: _selectedJobId,
                        onSelect: openMobileSheet,
                        onAddInvest: (j) => showCreateExpenseDialog(
                          context,
                          ref,
                          isManager: widget.isManager,
                          presetJobId: j.jobId,
                        ),
                        onCollect: (j) => showRecordCollectionDialog(
                          context,
                          ref,
                          job: j,
                          wallets: wallets,
                        ),
                        onAddBill: (j) => showAddJobBillDialog(
                          context,
                          ref,
                          job: j,
                          people: people,
                        ),
                      )
                    : Column(
                        children: [
                          for (final job in filtered) ...[
                            _MobileJobCard(
                              job: job,
                              aging: agingByJob[job.jobId],
                              onTap: () => openMobileSheet(job),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.searchCtrl,
    required this.statusFilter,
    required this.biteView,
    required this.onSearchChanged,
    required this.onStatusChanged,
    required this.onToggleView,
    required this.onNewJob,
    required this.onExportCsv,
  });

  final TextEditingController searchCtrl;
  final String statusFilter;
  final bool biteView;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<bool> onToggleView;
  final VoidCallback onNewJob;
  final VoidCallback onExportCsv;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 240,
            child: TextField(
              controller: searchCtrl,
              onChanged: onSearchChanged,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
                hintText: 'Search works & jobs...',
              ),
            ),
          ),
          DropdownButton<String>(
            value: statusFilter,
            items: const [
              DropdownMenuItem(value: 'all', child: Text('All Status')),
              DropdownMenuItem(value: 'open', child: Text('Open')),
              DropdownMenuItem(value: 'partially_paid', child: Text('Partially Paid')),
              DropdownMenuItem(value: 'settled', child: Text('Settled')),
            ],
            onChanged: (v) {
              if (v != null) onStatusChanged(v);
            },
          ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: true,
                icon: Icon(Icons.grid_view_rounded, size: 15),
                label: Text('Work Bites'),
              ),
              ButtonSegment(
                value: false,
                icon: Icon(Icons.table_rows_outlined, size: 15),
                label: Text('Table'),
              ),
            ],
            selected: {biteView},
            onSelectionChanged: (s) => onToggleView(s.first),
          ),
          FilledButton.icon(
            onPressed: onNewJob,
            icon: const Icon(Icons.add_task_outlined, size: 16),
            label: const Text('New Work Bite'),
          ),
          OutlinedButton.icon(
            onPressed: onExportCsv,
            icon: const Icon(Icons.download_outlined, size: 16),
            label: const Text('CSV'),
          ),
        ],
      ),
    );
  }
}

class _JobsDataTable extends StatelessWidget {
  const _JobsDataTable({
    required this.jobs,
    required this.agingByJob,
    required this.selectedJobId,
    required this.onSelect,
  });

  final List<JobProfitSummary> jobs;
  final Map<String, ReceivableAgingItem> agingByJob;
  final String? selectedJobId;
  final ValueChanged<JobProfitSummary> onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          columns: const [
            DataColumn(label: Text('Code / Title')),
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Revenue R'), numeric: true),
            DataColumn(label: Text('Costs E'), numeric: true),
            DataColumn(label: Text('Net P'), numeric: true),
            DataColumn(label: Text('Due'), numeric: true),
            DataColumn(label: Text('Status')),
          ],
          rows: [
            for (final j in jobs)
              DataRow(
                selected: j.jobId == selectedJobId,
                onSelectChanged: (_) => onSelect(j),
                cells: [
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${j.jobCode} • ${j.title}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Hishab: ${j.createdByName}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: SksColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  DataCell(Text(j.workDate)),
                  DataCell(_TabularMoney(j.revenue)),
                  DataCell(_TabularMoney(j.totalCost)),
                  DataCell(
                    _TabularMoney(
                      j.netProfit,
                      color: j.netProfitPPaisa >= 0
                          ? SksColors.positive
                          : SksColors.negative,
                    ),
                  ),
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _TabularMoney(
                          j.due,
                          color: j.duePaisa > 0 ? SksColors.warning : SksColors.positive,
                        ),
                        if (agingByJob[j.jobId] != null)
                          Text(
                            agingByJob[j.jobId]!.displayLabel,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: SksColors.negative,
                            ),
                          ),
                      ],
                    ),
                  ),
                  DataCell(StatusBadge(status: j.status)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MobileJobCard extends StatelessWidget {
  const _MobileJobCard({
    required this.job,
    required this.aging,
    required this.onTap,
  });

  final JobProfitSummary job;
  final ReceivableAgingItem? aging;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${job.jobCode} • ${job.title}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  StatusBadge(status: job.status),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Rev ${job.revenue.format()} − E ${job.totalCost.format()}'),
                  Text(
                    'Net ${job.netProfit.format()}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: job.netProfitPPaisa >= 0
                          ? SksColors.positive
                          : SksColors.negative,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Collected ${job.collected.format()}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  Text(
                    aging != null
                        ? 'Due ${job.due.format()} (${aging!.displayLabel})'
                        : 'Due ${job.due.format()}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: job.duePaisa > 0 ? SksColors.warning : SksColors.positive,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AttributionChip(
                createdByName: job.createdByName,
                createdByRole: job.createdByRole,
                lastEditedByName: job.lastEditedByName,
                lastEditedByRole: job.lastEditedByRole,
                lastEditedAt: job.lastEditedAt,
                version: job.version,
                compact: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobDetailPanel extends ConsumerWidget {
  const _JobDetailPanel({
    required this.job,
    required this.aging,
    required this.expenses,
    required this.wallets,
    required this.people,
    required this.pnl,
    required this.owners,
    required this.isManager,
    this.scrollController,
  });

  final JobProfitSummary job;
  final ReceivableAgingItem? aging;
  final List<ExpenseRecord> expenses;
  final List<WalletBalance> wallets;
  final List<UserProfile> people;
  final CompanyPnlSummary pnl;
  final List<OwnerPosition> owners;
  final bool isManager;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billsAsync = ref.watch(jobBillsProvider(job.jobId));
    final bills = billsAsync.asData?.value ?? const <JobBillRecord>[];

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${job.jobCode} • ${job.title}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            StatusBadge(status: job.status),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Work Date: ${job.workDate}${job.dueDate != null ? ' • Due Date: ${job.dueDate}' : ''}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        AttributionChip(
          createdByName: job.createdByName,
          createdByRole: job.createdByRole,
          lastEditedByName: job.lastEditedByName,
          lastEditedByRole: job.lastEditedByRole,
          lastEditedAt: job.lastEditedAt,
          version: job.version,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SksColors.surfaceAlt,
            borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
            border: Border.all(color: SksColors.border),
          ),
          child: Column(
            children: [
              _DetailMoneyRow('Agreed Revenue (R)', job.revenue),
              _DetailMoneyRow('Approved Expenses', Money(job.approvedExpensesPaisa)),
              _DetailMoneyRow('Approved Team Bills', Money(job.approvedJobBillsPaisa)),
              const Divider(height: 14),
              _DetailMoneyRow(
                'Total Direct Cost (E)',
                job.totalCost,
                bold: true,
              ),
              _DetailMoneyRow(
                'Net Profit (P = R − E)',
                job.netProfit,
                bold: true,
                color: job.netProfitPPaisa >= 0
                    ? SksColors.positive
                    : SksColors.negative,
              ),
              const Divider(height: 14),
              _DetailMoneyRow('Cash Collected', job.collected),
              _DetailMoneyRow(
                'Receivable Due',
                job.due,
                color: job.duePaisa > 0 ? SksColors.warning : SksColors.positive,
              ),
              if (job.clientCreditPaisa > 0)
                _DetailMoneyRow(
                  'Client Credit (Overpayment)',
                  Money(job.clientCreditPaisa),
                  color: SksColors.positive,
                ),
              _DetailMoneyRow(
                'Already Allocated',
                Money(job.alreadyAllocatedPaisa),
              ),
              _DetailMoneyRow(
                'Allocatable Profit Now',
                job.allocatableNow,
                bold: true,
                color: job.allocatableNowPaisa > 0
                    ? SksColors.positive
                    : SksColors.textMuted,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => showRecordCollectionDialog(
                context,
                ref,
                job: job,
                wallets: wallets,
              ),
              icon: const Icon(Icons.payments_outlined, size: 16),
              label: const Text('Collection'),
            ),
            OutlinedButton.icon(
              onPressed: () => showAddJobBillDialog(
                context,
                ref,
                job: job,
                people: people,
              ),
              icon: const Icon(Icons.assignment_ind_outlined, size: 16),
              label: const Text('Team Bill'),
            ),
            OutlinedButton.icon(
              onPressed: () => showCreateExpenseDialog(
                context,
                ref,
                isManager: isManager,
                presetJobId: job.jobId,
              ),
              icon: const Icon(Icons.receipt_outlined, size: 16),
              label: const Text('Expense'),
            ),
            if (!isManager)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: SksColors.brass),
                onPressed: job.allocatableNowPaisa <= 0
                    ? null
                    : () => showAllocateProfitDialog(
                          context,
                          ref,
                          job: job,
                          companyPnl: pnl,
                          ownerPositions: owners,
                        ),
                icon: const Icon(Icons.pie_chart_outline, size: 16),
                label: const Text('Allocate Profit'),
              ),
            if (!job.isLocked)
              OutlinedButton.icon(
                onPressed: () => showPasswordEditJobDialog(
                  context,
                  ref,
                  job: job,
                ),
                icon: const Icon(Icons.lock_open_outlined, size: 16),
                label: const Text('Edit Job'),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'LINKED EXPENSES (${expenses.length})',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        if (expenses.isEmpty)
          const Text('No job expenses yet.', style: TextStyle(fontSize: 12))
        else
          for (final e in expenses)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                title: Text('${e.voucherNo} • ${e.title}'),
                subtitle: Text('${e.expenseDate} • ${e.status}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TabularMoney(e.amount),
                    if (e.voucherPhotoPath != null)
                      IconButton(
                        icon: const Icon(Icons.image_outlined, size: 18),
                        onPressed: () => showVoucherPhotoDialog(
                          context,
                          ref,
                          voucherNo: e.voucherNo,
                          storagePath: e.voucherPhotoPath!,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 14),
        Text(
          'TEAM JOB BILLS (${bills.length})',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        if (billsAsync.isLoading)
          const LinearProgressIndicator()
        else if (bills.isEmpty)
          const Text('No team bills on this job.', style: TextStyle(fontSize: 12))
        else
          for (final b in bills)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            b.description,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        _TabularMoney(Money(b.amountPaisa)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    AttributionChip(
                      createdByName: b.createdByName,
                      createdByRole: b.createdByRole,
                      lastEditedByName: b.lastEditedByName,
                      lastEditedByRole: b.lastEditedByRole,
                      lastEditedAt: b.lastEditedAt,
                      version: b.version,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _TabularMoney extends StatelessWidget {
  const _TabularMoney(this.money, {this.color});
  final Money money;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      money.format(),
      textAlign: TextAlign.right,
      style: TextStyle(
        color: color,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _DetailMoneyRow extends StatelessWidget {
  const _DetailMoneyRow(
    this.label,
    this.amount, {
    this.bold = false,
    this.color,
  });

  final String label;
  final Money amount;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            amount.format(),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
