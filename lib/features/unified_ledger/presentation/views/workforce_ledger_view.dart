import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_controller.dart';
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
  String? _expandedId;
  String _statusFilter = 'all'; // 'all' | 'active' | 'inactive'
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
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final listAsync = ref.watch(staffSummariesProvider(widget.roleType));
    final list = listAsync.asData?.value ?? const <StaffLedgerSummary>[];
    final owners =
        ref.watch(ownerSummariesProvider).asData?.value ??
            const <OwnerLedgerSummary>[];

    final isMgr = widget.roleType == 'manager';
    final roleLabel = isMgr ? 'Manager' : 'Staff';
    final rolePlural = isMgr ? 'Managers' : 'Staff';

    final filtered = list.where((x) {
      if (_statusFilter == 'active') return x.isActive;
      if (_statusFilter == 'inactive') return !x.isActive;
      return true;
    }).toList();

    final totalPending = list.fold<int>(
      0,
      (s, x) => s + (x.pendingBalancePaisa > 0 ? x.pendingBalancePaisa : 0),
    );
    final totalPaid = list.fold<int>(
      0,
      (s, x) => s + x.totalPaidPaisa + x.totalAdvanceTakenPaisa,
    );

    final selected = filtered.isEmpty
        ? null
        : filtered.firstWhere(
            (x) => x.id == _selectedId,
            orElse: () => filtered.first,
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
                    'Tap any $roleLabel card for full profile details • Salaries accrue on the 1st of every month',
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<String>(
                    value: _statusFilter,
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All Status')),
                      DropdownMenuItem(value: 'active', child: Text('Active Only')),
                      DropdownMenuItem(
                        value: 'inactive',
                        child: Text('Deactivated'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _statusFilter = v);
                    },
                  ),
                  if (!isGuest) ...[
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
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (listAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: filtered.isEmpty && !listAsync.isLoading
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
                            list.isEmpty
                                ? 'No $rolePlural Added Yet'
                                : 'No Matching $rolePlural',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            list.isEmpty
                                ? 'Tap "Add $roleLabel" to add profile details and monthly salary rate.'
                                : 'Adjust the status filter to view all profiles.',
                            textAlign: TextAlign.center,
                          ),
                          if (list.isEmpty && !isGuest) ...[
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
                        ],
                      ),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, c) {
                    final isDesktop = c.maxWidth >= 900;
                    void openMobileKhata(StaffLedgerSummary person) {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => DraggableScrollableSheet(
                          initialChildSize: 0.85,
                          minChildSize: 0.5,
                          maxChildSize: 0.95,
                          expand: false,
                          builder: (_, ctrl) => _PersonKhataPanel(
                            initialPerson: person,
                            initialOwners: owners,
                            scrollController: ctrl,
                          ),
                        ),
                      );
                    }

                    final listView = ListView.separated(
                      padding: EdgeInsets.all(isDesktop ? 16 : 14),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final person = filtered[idx];
                        final isExpanded = _expandedId == person.id;
                        return _PersonCardWithDropdown(
                          person: person,
                          owners: owners,
                          selected: isDesktop && person.id == selected?.id,
                          expanded: isExpanded,
                          isDesktop: isDesktop,
                          onTap: () => setState(() {
                            _selectedId = person.id;
                            _expandedId = isExpanded ? null : person.id;
                          }),
                          onCloseDropdown: () =>
                              setState(() => _expandedId = null),
                          onOpenMobileKhata: isDesktop
                              ? null
                              : () => openMobileKhata(person),
                        );
                      },
                    );

                    if (isDesktop) {
                      return Row(
                        children: [
                          Expanded(child: listView),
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
                                initialPerson: selected,
                                initialOwners: owners,
                              ),
                            ),
                        ],
                      );
                    }

                    return listView;
                  },
                ),
        ),
      ],
    );
  }
}

Future<void> _confirmToggleStaffActive(
  BuildContext context,
  WidgetRef ref,
  StaffLedgerSummary person,
) async {
  final nextActive = !person.isActive;
  final verb = nextActive ? 'Reactivate' : 'Deactivate';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('$verb ${person.fullName}?'),
      content: Text(
        nextActive
            ? 'Reactivating resumes 1st-of-month auto salary accruals for ${person.fullName}. All past transactions stay intact.'
            : 'Deactivating pauses future 1st-of-month salary accruals for ${person.fullName}. All historical transactions, salary payments & balances stay 100% unchanged.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(verb),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await ref.read(unifiedRepositoryProvider).setStaffActive(
          personId: person.id,
          isActive: nextActive,
        );
    invalidateAllUnifiedProviders(ref.invalidate);
  }
}

class _PersonCardWithDropdown extends ConsumerWidget {
  const _PersonCardWithDropdown({
    required this.person,
    required this.owners,
    required this.selected,
    required this.expanded,
    required this.isDesktop,
    required this.onTap,
    required this.onCloseDropdown,
    this.onOpenMobileKhata,
  });

  final StaffLedgerSummary person;
  final List<OwnerLedgerSummary> owners;
  final bool selected;
  final bool expanded;
  final bool isDesktop;
  final VoidCallback onTap;
  final VoidCallback onCloseDropdown;
  final VoidCallback? onOpenMobileKhata;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PersonCard(
          person: person,
          owners: owners,
          selected: selected,
          expanded: expanded,
          onTap: onTap,
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: expanded
              ? _FloatingPersonDropdown(
                  person: person,
                  owners: owners,
                  isDesktop: isDesktop,
                  onClose: onCloseDropdown,
                  onOpenKhata: onOpenMobileKhata,
                )
              : const SizedBox.shrink(),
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
    required this.expanded,
    required this.onTap,
  });

  final StaffLedgerSummary person;
  final List<OwnerLedgerSummary> owners;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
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
          color: (selected || expanded) ? p.brass : p.border,
          width: (selected || expanded) ? 1.8 : 1.0,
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
                backgroundColor: !person.isActive
                    ? p.textMuted
                    : (p.isDark
                        ? p.surfaceAlt
                        : (person.roleType == 'manager'
                            ? SksColors.managerSlate
                            : SksColors.inkNavy)),
                foregroundColor: const Color(0xFFFFFFFF),
                child: Text(person.fullName.characters.first.toUpperCase()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            person.designation == null
                                ? person.fullName
                                : '${person.fullName} • ${person.designation}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: person.isActive
                                  ? p.textPrimary
                                  : p.textSecondary,
                            ),
                          ),
                        ),
                        if (!person.isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.warningBg,
                              borderRadius:
                                  BorderRadius.circular(SksSpacing.radiusSm),
                              border: Border.all(
                                color: p.warning.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              'DEACTIVATED',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: p.warning,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Rate: ${person.monthlyRate.format()} • Paid: ${person.totalPaid.format()}${person.totalAdvanceTakenPaisa > 0 ? ' • Adv: ${Money(person.totalAdvanceTakenPaisa).format()}' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        color: p.textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (!isGuest) ...[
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        person.pendingBalance.format(),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: pendingColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        expanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 18,
                        color: p.textMuted,
                      ),
                    ],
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

class _FloatingPersonDropdown extends ConsumerWidget {
  const _FloatingPersonDropdown({
    required this.person,
    required this.owners,
    required this.isDesktop,
    required this.onClose,
    this.onOpenKhata,
  });

  final StaffLedgerSummary person;
  final List<OwnerLedgerSummary> owners;
  final bool isDesktop;
  final VoidCallback onClose;
  final VoidCallback? onOpenKhata;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final roleLabel = person.roleType == 'manager' ? 'Manager' : 'Staff';
    final pending = person.pendingBalancePaisa;
    final statusColor = person.isActive ? p.positive : p.warning;

    return Container(
      margin: const EdgeInsets.only(top: 6, left: 6, right: 6, bottom: 4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        border: Border.all(color: p.brass.withValues(alpha: 0.75), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: p.isDark ? 0.45 : 0.14),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.badge_outlined, size: 16, color: p.brass),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${roleLabel.toUpperCase()} PROFILE DETAILS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: p.brass,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: person.isActive ? p.positiveBg : p.warningBg,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    person.isActive ? 'ACTIVE' : 'DEACTIVATED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Close details',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onClose,
                ),
              ],
            ),
            const Divider(height: 16),
            LayoutBuilder(
              builder: (ctx, c) {
                final itemW =
                    c.maxWidth >= 620 ? (c.maxWidth - 24) / 3 : (c.maxWidth >= 380 ? (c.maxWidth - 12) / 2 : c.maxWidth);
                final fields = <(String, String, Color?)>[
                  ('Full Name', person.fullName, null),
                  ('Role Type', roleLabel, null),
                  ('Designation', person.designation ?? '—', null),
                  ('Phone Number', person.phone ?? '—', null),
                  ('Address', person.address ?? '—', null),
                  ('Join Date', person.joinDate, null),
                  ('Monthly Salary Rate', person.monthlyRate.format(), null),
                  (
                    'Total Accrued Salary',
                    Money(person.totalAccruedPaisa).format(),
                    null,
                  ),
                  (
                    'Previous Due Added',
                    Money(person.totalPreviousDuePaisa).format(),
                    null,
                  ),
                  (
                    'Advance Taken',
                    Money(person.totalAdvanceTakenPaisa).format(),
                    null,
                  ),
                  ('Total Paid', person.totalPaid.format(), p.positive),
                  (
                    pending > 0
                        ? 'Current Pending Due'
                        : pending < 0
                            ? 'Advance Owed'
                            : 'Current Balance',
                    person.pendingBalance.format(),
                    pending > 0
                        ? p.warning
                        : pending < 0
                            ? p.negative
                            : p.positive,
                  ),
                  (
                    'Latest Salary Month',
                    person.latestSalaryMonth ?? 'None yet',
                    null,
                  ),
                  ('Last Paid Date', person.lastPaidDate ?? 'Not paid yet', null),
                  ('Notes', person.notes ?? '—', null),
                ];

                return Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final f in fields)
                      SizedBox(
                        width: itemW,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceAlt,
                            borderRadius:
                                BorderRadius.circular(SksSpacing.radiusSm),
                            border: Border.all(color: p.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.$1,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.textMuted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                f.$2,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: f.$3 ?? p.textPrimary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!isDesktop && onOpenKhata != null)
                  FilledButton.icon(
                    onPressed: onOpenKhata,
                    icon: const Icon(Icons.receipt_long_outlined, size: 15),
                    label: const Text('Salary & Khata'),
                  ),
                if (!isGuest) ...[
                  OutlinedButton.icon(
                    onPressed: () => showEditStaffProfileDialog(
                      context,
                      ref,
                      person: person,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit Info & Rate'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _confirmToggleStaffActive(context, ref, person),
                    icon: Icon(
                      person.isActive
                          ? Icons.pause_circle_outline
                          : Icons.play_circle_outline,
                      size: 15,
                    ),
                    label: Text(person.isActive ? 'Deactivate' : 'Reactivate'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.negative,
                      side: BorderSide(color: p.negative.withValues(alpha: 0.5)),
                    ),
                    onPressed: () => showVerifyTotpDeleteDialog(
                      context,
                      ref,
                      entityType: 'staff_person',
                      entryId: person.id,
                      entryTitle: '${person.fullName} ($roleLabel)',
                      amountText:
                          'Paid: ${person.totalPaid.format()} • Pending: ${person.pendingBalance.format()}',
                    ),
                    icon: const Icon(Icons.delete_outline, size: 15),
                    label: const Text('Delete (2FA)'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonKhataPanel extends ConsumerWidget {
  const _PersonKhataPanel({
    required this.initialPerson,
    required this.initialOwners,
    this.scrollController,
  });

  final StaffLedgerSummary initialPerson;
  final List<OwnerLedgerSummary> initialOwners;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final liveStaff =
        ref.watch(staffSummariesProvider(initialPerson.roleType)).asData?.value;
    final person = liveStaff == null
        ? initialPerson
        : liveStaff.firstWhere(
            (x) => x.id == initialPerson.id,
            orElse: () => initialPerson,
          );
    final owners =
        ref.watch(ownerSummariesProvider).asData?.value ?? initialOwners;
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
                  if (person.phone != null || person.address != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        [
                          if (person.phone != null) person.phone!,
                          if (person.address != null) person.address!,
                        ].join(' • '),
                        style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                      ),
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
        if (!isGuest)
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
                onPressed: () => showEditStaffProfileDialog(
                  context,
                  ref,
                  person: person,
                ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit Info & Rate'),
              ),
              OutlinedButton.icon(
                onPressed: () => _confirmToggleStaffActive(context, ref, person),
                icon: Icon(
                  person.isActive
                      ? Icons.pause_circle_outline
                      : Icons.play_circle_outline,
                  size: 16,
                ),
                label: Text(person.isActive ? 'Deactivate' : 'Reactivate'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.negative,
                  side: BorderSide(color: p.negative.withValues(alpha: 0.5)),
                ),
                onPressed: () => showVerifyTotpDeleteDialog(
                  context,
                  ref,
                  entityType: 'staff_person',
                  entryId: person.id,
                  entryTitle: person.fullName,
                  amountText:
                      'Paid: ${person.totalPaid.format()} • Pending: ${person.pendingBalance.format()}',
                ),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Delete'),
              ),
            ],
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: p.warningBg,
              borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
              border: Border.all(color: p.warning.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.visibility_outlined, size: 15, color: p.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Read-Only Guest View • Salary actions & edits disabled',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.warning,
                    ),
                  ),
                ),
              ],
            ),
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
                    if (!isGuest)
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
