import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';
import '../widgets/unified_dialogs.dart';

/// Shared TallyKhata Workforce ledger used by both Manager and Staff pages.
class WorkforceLedgerView extends ConsumerStatefulWidget {
  const WorkforceLedgerView({super.key, required this.roleType});

  final String roleType; // 'manager' | 'staff'

  @override
  ConsumerState<WorkforceLedgerView> createState() =>
      _WorkforceLedgerViewState();
}

class _WorkforceLedgerViewState extends ConsumerState<WorkforceLedgerView> {
  String? _selectedId;
  bool _syncing = false;

  Future<void> _syncMonth() async {
    setState(() => _syncing = true);
    try {
      final count =
          await ref.read(unifiedRepositoryProvider).syncMonthlyPayroll();
      invalidateAllUnifiedProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '1st-of-month salaries synced ($count new accruals added).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Sync failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final listAsync = ref.watch(staffSummariesProvider(widget.roleType));
    final list = listAsync.asData?.value ?? const <StaffLedgerSummary>[];
    final owners =
        ref.watch(ownerSummariesProvider).asData?.value ??
            const <OwnerLedgerSummary>[];

    final isMgr = widget.roleType == 'manager';
    final roleLabel = isMgr ? 'Manager' : 'Staff';
    final rolePlural = isMgr ? 'Managers' : 'Staff';

    final totalPending = list.fold<int>(
      0,
      (s, x) => s + (x.pendingBalancePaisa > 0 ? x.pendingBalancePaisa : 0),
    );
    final totalPaid = list.fold<int>(0, (s, x) => s + x.totalPaidPaisa);

    final selected = list.isEmpty
        ? null
        : list.firstWhere(
            (x) => x.id == _selectedId,
            orElse: () => list.first,
          );

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${rolePlural.toUpperCase()} (${list.length}) • Pending Due: ${Money(totalPending).format()} • Paid: ${Money(totalPaid).format()}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    'Salaries auto-accrue on the 1st of every month as Pending Due • Owner payments split across owners',
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _syncing ? null : _syncMonth,
                    icon: const Icon(Icons.sync, size: 16),
                    label: Text(_syncing ? 'Syncing...' : 'Sync 1st-of-Month'),
                  ),
                  FilledButton.icon(
                    onPressed: () => showAddStaffDialog(
                      context,
                      ref,
                      roleType: widget.roleType,
                    ),
                    icon: const Icon(Icons.add, size: 17),
                    label: Text('Add $roleLabel'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (listAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: list.isEmpty && !listAsync.isLoading
              ? Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isMgr
                                ? Icons.engineering_outlined
                                : Icons.badge_outlined,
                            size: 40,
                            color: p.brass,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No $rolePlural Added Yet',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap "Add $roleLabel" to add profile details and monthly salary rate.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => showAddStaffDialog(
                              context,
                              ref,
                              roleType: widget.roleType,
                            ),
                            icon: const Icon(Icons.add, size: 17),
                            label: Text('Add First $roleLabel'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, c) {
                    final isDesktop = c.maxWidth >= 900;
                    if (isDesktop) {
                      return Row(
                        children: [
                          Expanded(
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: list.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) => _PersonCard(
                                person: list[idx],
                                owners: owners,
                                selected: list[idx].id == selected?.id,
                                onTap: () =>
                                    setState(() => _selectedId = list[idx].id),
                              ),
                            ),
                          ),
                          if (selected != null)
                            Container(
                              width: 450,
                              decoration: BoxDecoration(
                                color: p.surface,
                                border: Border(
                                  left: BorderSide(color: p.border),
                                ),
                              ),
                              child: _PersonKhataPanel(
                                person: selected,
                                owners: owners,
                              ),
                            ),
                        ],
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) => _PersonCard(
                        person: list[idx],
                        owners: owners,
                        selected: false,
                        onTap: () {
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => DraggableScrollableSheet(
                              initialChildSize: 0.85,
                              minChildSize: 0.5,
                              maxChildSize: 0.95,
                              expand: false,
                              builder: (_, ctrl) => _PersonKhataPanel(
                                person: list[idx],
                                owners: owners,
                                scrollController: ctrl,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PersonCard extends ConsumerWidget {
  const _PersonCard({
    required this.person,
    required this.owners,
    required this.selected,
    required this.onTap,
  });

  final StaffLedgerSummary person;
  final List<OwnerLedgerSummary> owners;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final pending = person.pendingBalancePaisa;
    final pendingColor = pending > 0
        ? p.warning
        : pending < 0
            ? p.negative
            : p.positive;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        side: BorderSide(
          color: selected ? p.brass : p.border,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: p.isDark
                    ? p.surfaceAlt
                    : (person.roleType == 'manager'
                        ? SksColors.managerSlate
                        : SksColors.inkNavy),
                foregroundColor: const Color(0xFFFFFFFF),
                child: Text(person.fullName.characters.first.toUpperCase()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.designation == null
                          ? person.fullName
                          : '${person.fullName} • ${person.designation}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Rate: ${person.monthlyRate.format()} • Paid Total: ${person.totalPaid.format()}',
                      style: TextStyle(
                        fontSize: 12,
                        color: p.textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (pending > 0)
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => showStaffTxnDialog(
                              context,
                              ref,
                              person: person,
                              owners: owners,
                              initialType: 'salary_payment',
                            ),
                            icon: const Icon(Icons.payments_outlined, size: 14),
                            label: const Text('Pay Salary'),
                          ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => showStaffTxnDialog(
                            context,
                            ref,
                            person: person,
                            owners: owners,
                            initialType: 'previous_due',
                          ),
                          icon: const Icon(Icons.history_outlined, size: 14),
                          label: const Text('+ Prev Due'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    pending > 0
                        ? 'PENDING DUE'
                        : pending < 0
                            ? 'ADVANCE OWED'
                            : 'SETTLED',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: p.textMuted,
                    ),
                  ),
                  Text(
                    person.pendingBalance.format(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: pendingColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonKhataPanel extends ConsumerWidget {
  const _PersonKhataPanel({
    required this.person,
    required this.owners,
    this.scrollController,
  });

  final StaffLedgerSummary person;
  final List<OwnerLedgerSummary> owners;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final txnsAsync = ref.watch(staffTxnsProvider(person.id));
    final txns = txnsAsync.asData?.value ?? const <StaffTxn>[];

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.fullName,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text(
                    'Monthly Rate: ${person.monthlyRate.format()} • Total Paid: ${person.totalPaid.format()}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Text(
              person.pendingBalance.format(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: person.pendingBalancePaisa > 0 ? p.warning : p.positive,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => showStaffTxnDialog(
                context,
                ref,
                person: person,
                owners: owners,
                initialType: 'salary_payment',
              ),
              icon: const Icon(Icons.payments_outlined, size: 16),
              label: const Text('Pay Salary'),
            ),
            OutlinedButton.icon(
              onPressed: () => showStaffTxnDialog(
                context,
                ref,
                person: person,
                owners: owners,
                initialType: 'previous_due',
              ),
              icon: const Icon(Icons.history_outlined, size: 16),
              label: const Text('Previous Due'),
            ),
            OutlinedButton.icon(
              onPressed: () => showStaffTxnDialog(
                context,
                ref,
                person: person,
                owners: owners,
                initialType: 'advance_taken',
              ),
              icon: const Icon(Icons.fast_forward_outlined, size: 16),
              label: const Text('Give Advance'),
            ),
            OutlinedButton.icon(
              onPressed: () => showEditStaffRateDialog(
                context,
                ref,
                person: person,
              ),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit Rate'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'SALARY & LEDGER HISTORY (${txns.length})',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: p.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (txnsAsync.isLoading)
          const LinearProgressIndicator()
        else if (txns.isEmpty)
          const Text('No salary or ledger transactions yet.')
        else
          for (final t in txns)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                title: Text(t.title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${t.txDate} • ${t.paymentSource.replaceAll('_', ' ')}${t.ownerSplits.isNotEmpty ? ' • ${t.ownerSplits.map((s) => '${s.ownerName}: ${Money(s.amountPaisa).format()}').join(', ')}' : ''}${t.notes != null && t.ownerSplits.isEmpty ? ' • ${t.notes}' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t.increasesPending
                          ? '+${t.amount.format()}'
                          : '−${t.amount.format()}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: t.increasesPending ? p.warning : p.positive,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete entry (Google Authenticator)',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => showVerifyTotpDeleteDialog(
                        context,
                        ref,
                        entityType: 'staff_txn',
                        entryId: t.id,
                        entryTitle: t.title,
                        amountText: t.amount.format(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
