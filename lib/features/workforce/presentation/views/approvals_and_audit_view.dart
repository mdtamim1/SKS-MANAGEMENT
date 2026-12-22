import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_models.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../ledger/domain/ledger_models.dart';
import '../../../ledger/presentation/ledger_providers.dart';
import '../../../ledger/presentation/widgets/attribution_chip.dart';
import '../../domain/workforce_models.dart';
import '../workforce_providers.dart';

class ApprovalsAndAuditView extends ConsumerStatefulWidget {
  const ApprovalsAndAuditView({
    super.key,
    required this.currentUserId,
    required this.isSuperAdmin,
    this.extraReportHeader,
  });

  final String currentUserId;
  final bool isSuperAdmin;
  final Widget? extraReportHeader;

  @override
  ConsumerState<ApprovalsAndAuditView> createState() =>
      _ApprovalsAndAuditViewState();
}

class _ApprovalsAndAuditViewState
    extends ConsumerState<ApprovalsAndAuditView> {
  int _tabIdx = 0; // 0 Approvals, 1 Period Locks, 2 Audit Log, 3 Governance

  Future<void> _decideApproval(
    ApprovalItem item,
    String decision,
  ) async {
    final noteCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${decision == 'approved' ? 'Approve' : 'Reject'} ${item.entityType.toUpperCase()}',
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Amount: ${item.amount.format()}'),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Decision Note (Optional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: decision == 'rejected'
                ? FilledButton.styleFrom(backgroundColor: SksColors.negative)
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(decision == 'approved' ? 'Confirm Approve' : 'Confirm Reject'),
          ),
        ],
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirm != true) return;

    try {
      await ref.read(workforceRepositoryProvider).decideApproval(
            approvalId: item.id,
            decision: decision,
            note: note.isEmpty ? null : note,
          );
      invalidateAllLedgerProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Request marked $decision.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Approval failed: $e')),
        );
      }
    }
  }

  Future<void> _showLockPeriodDialog() async {
    var month = DateTime(DateTime.now().year, DateTime.now().month, 1);
    final reasonCtrl = TextEditingController(text: 'Monthly financial close');
    String? err;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Lock Accounting Month'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Locking a month blocks all backdated creations, edits, or reversals inside that calendar month. Only Super Admin (AAL2) can unlock it.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 10),
                if (err != null) ...[
                  Text(
                    err!,
                    style: const TextStyle(color: SksColors.negative, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                ],
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: month,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setDlg(() => month = DateTime(picked.year, picked.month, 1));
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Period Month'),
                    child: Text(
                      '${month.year}-${month.month.toString().padLeft(2, '0')}',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(labelText: 'Closing Reason'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(workforceRepositoryProvider).lockPeriod(
                        periodMonth: month,
                        reason: reasonCtrl.text.trim(),
                      );
                  invalidateAllLedgerProviders(ref.invalidate);
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } catch (e) {
                  setDlg(() => err = e.toString());
                }
              },
              child: const Text('Lock Period'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Period locked.')),
      );
    }
  }

  Future<void> _unlockPeriodDialog(PeriodLockRecord lock) async {
    final reasonCtrl = TextEditingController();
    String? err;
    final month = DateTime.parse(lock.periodMonth);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Unlock Period • ${lock.periodMonth}'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (err != null) ...[
                  Text(
                    err!,
                    style: const TextStyle(color: SksColors.negative, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Audit Reason (>= 10 characters) *',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (reasonCtrl.text.trim().length < 10) {
                  setDlg(() => err = 'Reason must be at least 10 characters.');
                  return;
                }
                try {
                  await ref.read(workforceRepositoryProvider).unlockPeriod(
                        periodMonth: month,
                        reason: reasonCtrl.text.trim(),
                      );
                  invalidateAllLedgerProviders(ref.invalidate);
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } catch (e) {
                  setDlg(() => err = e.toString());
                }
              },
              child: const Text('Unlock Period'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Period unlocked.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final approvals =
        ref.watch(approvalsProvider).asData?.value ?? const <ApprovalItem>[];
    final locks =
        ref.watch(periodLocksProvider).asData?.value ?? const <PeriodLockRecord>[];
    final logs =
        ref.watch(auditLogsProvider).asData?.value ?? const <AuditLogRecord>[];
    final thresholds = ref.watch(approvalThresholdsProvider).asData?.value ??
        const <ApprovalThresholdRecord>[];
    final permissions = ref.watch(managerPermissionsProvider).asData?.value ??
        const <ManagerPermissionRecord>[];
    final people =
        ref.watch(directoryProfilesProvider(null)).asData?.value ??
            const <UserProfile>[];
    final owners =
        ref.watch(ownerPositionsProvider).asData?.value ?? const <OwnerPosition>[];
    final wallets =
        ref.watch(walletsProvider).asData?.value ?? const <WalletBalance>[];

    final peopleMap = <String, UserProfile>{for (final p in people) p.id: p};
    final activeOwnersCount = owners.where((o) => o.status == 'active').length;
    final pendingCount = approvals.where((a) => a.status == 'pending').length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 0,
                    label: Text('Approvals ($pendingCount)'),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('Period Locks (${locks.where((l) => l.isLocked).length})'),
                  ),
                  const ButtonSegment(value: 2, label: Text('Audit Trail')),
                  const ButtonSegment(value: 3, label: Text('Governance')),
                ],
                selected: {_tabIdx},
                onSelectionChanged: (s) => setState(() => _tabIdx = s.first),
              ),
              if (_tabIdx == 1)
                FilledButton.icon(
                  onPressed: _showLockPeriodDialog,
                  icon: const Icon(Icons.lock_outline, size: 16),
                  label: const Text('Lock Month'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_tabIdx) {
            0 => _ApprovalsTab(
                approvals: approvals,
                peopleMap: peopleMap,
                currentUserId: widget.currentUserId,
                isSuperAdmin: widget.isSuperAdmin,
                activeOwnersCount: activeOwnersCount,
                onDecide: _decideApproval,
                extraHeader: widget.extraReportHeader,
              ),
            1 => _PeriodLocksTab(
                locks: locks,
                isSuperAdmin: widget.isSuperAdmin,
                onUnlock: _unlockPeriodDialog,
              ),
            2 => _AuditLogsTab(logs: logs),
            _ => _GovernanceTab(
                thresholds: thresholds,
                permissions: permissions,
                peopleMap: peopleMap,
                wallets: wallets,
                isSuperAdmin: widget.isSuperAdmin,
              ),
          },
        ),
      ],
    );
  }
}

class _ApprovalsTab extends StatelessWidget {
  const _ApprovalsTab({
    required this.approvals,
    required this.peopleMap,
    required this.currentUserId,
    required this.isSuperAdmin,
    required this.activeOwnersCount,
    required this.onDecide,
    this.extraHeader,
  });

  final List<ApprovalItem> approvals;
  final Map<String, UserProfile> peopleMap;
  final String currentUserId;
  final bool isSuperAdmin;
  final int activeOwnersCount;
  final Future<void> Function(ApprovalItem, String) onDecide;
  final Widget? extraHeader;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (extraHeader != null) ...[
          extraHeader!,
          const SizedBox(height: 16),
        ],
        const Text(
          'THRESHOLD & CO-OWNER APPROVAL QUEUE',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (approvals.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No approval requests recorded yet.'),
            ),
          )
        else
          for (final item in approvals)
            _ApprovalCard(
              item: item,
              requester: peopleMap[item.requestedBy],
              decider: item.decidedBy != null ? peopleMap[item.decidedBy] : null,
              isSelfRequest: item.requestedBy == currentUserId,
              coOwnerBlocked: isSuperAdmin &&
                  item.entityType == 'drawing' &&
                  activeOwnersCount > 1,
              onDecide: onDecide,
            ),
      ],
    );
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({
    required this.item,
    required this.requester,
    required this.decider,
    required this.isSelfRequest,
    required this.coOwnerBlocked,
    required this.onDecide,
  });

  final ApprovalItem item;
  final UserProfile? requester;
  final UserProfile? decider;
  final bool isSelfRequest;
  final bool coOwnerBlocked;
  final Future<void> Function(ApprovalItem, String) onDecide;

  @override
  Widget build(BuildContext context) {
    final canAct = item.status == 'pending' && !isSelfRequest && !coOwnerBlocked;
    final refNo = item.payloadSnapshot['voucher_no'] ??
        item.payloadSnapshot['payout_no'] ??
        item.payloadSnapshot['tx_no'] ??
        item.entityId.substring(0, 8);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.entityType.toUpperCase()} • $refNo',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  item.amount.format(),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(status: item.status == 'pending' ? 'pending_approval' : item.status),
                Text(
                  'Requested by: ${requester?.fullName ?? item.requestedBy}',
                  style: const TextStyle(fontSize: 12),
                ),
                if (decider != null)
                  Text(
                    'Decided by: ${decider!.fullName}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: SksColors.textSecondary,
                    ),
                  ),
              ],
            ),
            if (item.decisionNote != null && item.decisionNote!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Note: ${item.decisionNote}',
                style: const TextStyle(
                  fontSize: 12,
                  color: SksColors.textSecondary,
                ),
              ),
            ],
            if (item.status == 'pending') ...[
              const SizedBox(height: 10),
              if (isSelfRequest)
                const Text(
                  'Self-approval forbidden: a co-owner or Super Admin must decide this request.',
                  style: TextStyle(fontSize: 11.5, color: SksColors.warning),
                )
              else if (coOwnerBlocked)
                const Text(
                  'Multiple active Owners exist: Co-Owner approval required for Drawings.',
                  style: TextStyle(fontSize: 11.5, color: SksColors.warning),
                )
              else if (canAct)
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: () => onDecide(item, 'approved'),
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Approve'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SksColors.negative,
                      ),
                      onPressed: () => onDecide(item, 'rejected'),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Reject'),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PeriodLocksTab extends StatelessWidget {
  const _PeriodLocksTab({
    required this.locks,
    required this.isSuperAdmin,
    required this.onUnlock,
  });

  final List<PeriodLockRecord> locks;
  final bool isSuperAdmin;
  final Future<void> Function(PeriodLockRecord) onUnlock;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (locks.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No accounting periods have been locked yet.'),
            ),
          )
        else
          for (final l in locks)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(
                  l.isLocked ? Icons.lock_outline : Icons.lock_open_outlined,
                  color: l.isLocked ? SksColors.negative : SksColors.positive,
                ),
                title: Text(
                  '${l.periodMonth} • ${l.isLocked ? 'LOCKED' : 'OPEN'}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${l.reason ?? ''}\nUpdated: ${formatLocalTimestamp(l.unlockedAt ?? l.lockedAt)}',
                ),
                trailing: l.isLocked && isSuperAdmin
                    ? OutlinedButton(
                        onPressed: () => onUnlock(l),
                        child: const Text('Unlock (AAL2)'),
                      )
                    : null,
              ),
            ),
      ],
    );
  }
}

class _AuditLogsTab extends StatelessWidget {
  const _AuditLogsTab({required this.logs});
  final List<AuditLogRecord> logs;

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) {
      return const Center(child: Text('No audit logs recorded yet.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: logs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final log = logs[idx];
        return Card(
          child: ListTile(
            title: Text(
              '${log.action} • ${log.entityType} (${log.actorName} • ${formatRoleShort(log.actorRole)})',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
            subtitle: Text(
              '${log.reason ?? 'No note'} • ${formatLocalTimestamp(log.createdAt)}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: OutlinedButton(
              onPressed: () {
                const enc = JsonEncoder.withIndent('  ');
                showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Audit Diff • ${log.action}'),
                    content: SizedBox(
                      width: 520,
                      height: 360,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (log.beforeJson != null) ...[
                              const Text(
                                'BEFORE',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              SelectableText(
                                enc.convert(log.beforeJson),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (log.afterJson != null) ...[
                              const Text(
                                'AFTER',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              SelectableText(
                                enc.convert(log.afterJson),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ],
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
              },
              child: const Text('Diff'),
            ),
          ),
        );
      },
    );
  }
}

class _GovernanceTab extends ConsumerWidget {
  const _GovernanceTab({
    required this.thresholds,
    required this.permissions,
    required this.peopleMap,
    required this.wallets,
    required this.isSuperAdmin,
  });

  final List<ApprovalThresholdRecord> thresholds;
  final List<ManagerPermissionRecord> permissions;
  final Map<String, UserProfile> peopleMap;
  final List<WalletBalance> wallets;
  final bool isSuperAdmin;

  Future<void> _editThreshold(
    BuildContext context,
    WidgetRef ref,
    ApprovalThresholdRecord rec,
  ) async {
    final amtCtrl = TextEditingController(
      text: (rec.thresholdPaisa / 100).toStringAsFixed(2),
    );
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Approval Threshold • ${rec.entityType}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Threshold (৳ BDT)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Audit Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final paisa = Money.parse(amtCtrl.text).paisa;
              await ref.read(workforceRepositoryProvider).setApprovalThreshold(
                    entityType: rec.entityType,
                    thresholdPaisa: paisa,
                    reason: reasonCtrl.text.trim(),
                  );
              invalidateAllLedgerProviders(ref.invalidate);
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    amtCtrl.dispose();
    reasonCtrl.dispose();
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Approval threshold updated.')),
      );
    }
  }

  Future<void> _editManagerPerm(
    BuildContext context,
    WidgetRef ref,
    ManagerPermissionRecord perm,
    UserProfile? profile,
  ) async {
    var canCreateJobs = perm.canCreateJobs;
    var canEditJobs = perm.canEditOwnJobs;
    var canCreateExp = perm.canCreateExpenses;
    var canEditExp = perm.canEditOwnExpenses;
    var canIssuePayouts = perm.canIssuePayouts;
    final maxCtrl = TextEditingController(
      text: (perm.maxPayoutPaisa / 100).toStringAsFixed(2),
    );
    var walletId = perm.allowedWalletId;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Manager Permissions • ${profile?.fullName ?? perm.profileId}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    value: canCreateJobs,
                    onChanged: (v) => setDlg(() => canCreateJobs = v),
                    title: const Text('Create Jobs'),
                  ),
                  SwitchListTile(
                    value: canEditJobs,
                    onChanged: (v) => setDlg(() => canEditJobs = v),
                    title: const Text('Edit Own Jobs (with Password Gate)'),
                  ),
                  SwitchListTile(
                    value: canCreateExp,
                    onChanged: (v) => setDlg(() => canCreateExp = v),
                    title: const Text('Post Operating Expenses'),
                  ),
                  SwitchListTile(
                    value: canEditExp,
                    onChanged: (v) => setDlg(() => canEditExp = v),
                    title: const Text('Edit Own Operating Expenses'),
                  ),
                  SwitchListTile(
                    value: canIssuePayouts,
                    onChanged: (v) => setDlg(() => canIssuePayouts = v),
                    title: const Text('Issue Staff Payouts'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: maxCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Max Auto-Posted Payout Limit (৳)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    initialValue: walletId,
                    decoration: const InputDecoration(labelText: 'Allowed Wallet'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Any Custodian/Assigned Wallet'),
                      ),
                      for (final w in wallets)
                        DropdownMenuItem<String?>(
                          value: w.walletId,
                          child: Text(w.name),
                        ),
                    ],
                    onChanged: (v) => setDlg(() => walletId = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final maxPaisa = Money.parse(maxCtrl.text).paisa;
                await ref.read(workforceRepositoryProvider).setManagerPermissions(
                      profileId: perm.profileId,
                      canCreateJobs: canCreateJobs,
                      canEditOwnJobs: canEditJobs,
                      canCreateExpenses: canCreateExp,
                      canEditOwnExpenses: canEditExp,
                      canIssuePayouts: canIssuePayouts,
                      maxPayoutPaisa: maxPaisa,
                      allowedWalletId: walletId,
                    );
                invalidateAllLedgerProviders(ref.invalidate);
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              },
              child: const Text('Save Permissions'),
            ),
          ],
        ),
      ),
    );
    maxCtrl.dispose();
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Manager permissions updated.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'APPROVAL THRESHOLDS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        for (final t in thresholds)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(t.entityType.toUpperCase()),
              subtitle: Text(
                isSuperAdmin
                    ? 'Tap Edit to adjust approval gate'
                    : 'Configured by Super Admin (AAL2)',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.threshold.format(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (isSuperAdmin) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => _editThreshold(context, ref, t),
                      child: const Text('Edit'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 18),
        const Text(
          'MANAGER PAYOUT & EDIT PERMISSIONS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (permissions.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('No manager permission overrides configured yet.'),
            ),
          )
        else
          for (final perm in permissions)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  peopleMap[perm.profileId]?.fullName ?? perm.profileId,
                ),
                subtitle: Text(
                  'Payouts: ${perm.canIssuePayouts ? 'Allowed' : 'Blocked'} • Max Auto: ${perm.maxPayout.format()} • Edit Own: ${perm.canEditOwnJobs || perm.canEditOwnExpenses}',
                ),
                trailing: OutlinedButton(
                  onPressed: () => _editManagerPerm(
                    context,
                    ref,
                    perm,
                    peopleMap[perm.profileId],
                  ),
                  child: const Text('Configure'),
                ),
              ),
            ),
      ],
    );
  }
}
