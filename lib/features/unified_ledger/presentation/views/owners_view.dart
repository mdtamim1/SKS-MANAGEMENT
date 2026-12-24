import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';
import '../widgets/unified_dialogs.dart';

class OwnersView extends ConsumerStatefulWidget {
  const OwnersView({super.key});

  @override
  ConsumerState<OwnersView> createState() => _OwnersViewState();
}

class _OwnersViewState extends ConsumerState<OwnersView> {
  String? _selectedOwnerId;
  String? _expandedOwnerId;
  String _statusFilter = 'all'; // 'all' | 'active' | 'inactive'

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final ownersAsync = ref.watch(ownerSummariesProvider);
    final owners = ownersAsync.asData?.value ?? const <OwnerLedgerSummary>[];
    final activeOwners = owners.where((o) => o.isActive).toList();
    final filtered = owners.where((o) {
      if (_statusFilter == 'active') return o.isActive;
      if (_statusFilter == 'inactive') return !o.isActive;
      return true;
    }).toList();

    final totalBalance =
        owners.fold<int>(0, (s, o) => s + o.currentBalancePaisa);

    final selected = filtered.isEmpty
        ? null
        : filtered.firstWhere(
            (o) => o.id == _selectedOwnerId,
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
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: totalBalance >= 0 ? p.positiveBg : p.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                  border: Border.all(
                    color: (totalBalance >= 0 ? p.positive : p.negative)
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'OVERALL OWNERS BALANCE (${owners.length})',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: p.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      Money(totalBalance).format(showPlusSign: true),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: totalBalance >= 0 ? p.positive : p.negative,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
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
                      DropdownMenuItem(
                        value: 'active',
                        child: Text('Active Only'),
                      ),
                      DropdownMenuItem(
                        value: 'inactive',
                        child: Text('Deactivated'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _statusFilter = v);
                    },
                  ),
                  if (!isGuest)
                    FilledButton.icon(
                      onPressed: () => showAddOwnerDialog(context, ref),
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('Add Owner'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (ownersAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: filtered.isEmpty && !ownersAsync.isLoading
              ? Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.account_balance_outlined,
                              size: 40, color: p.brass),
                          const SizedBox(height: 10),
                          Text(
                            owners.isEmpty
                                ? 'No Owners Added Yet'
                                : 'No Matching Owners',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            owners.isEmpty
                                ? (isGuest
                                    ? 'No Owner Ledgers Yet'
                                    : 'Tap "Add Owner" to add an owner ledger and track their balance.')
                                : 'Adjust the status filter to view all owner profiles.',
                            textAlign: TextAlign.center,
                          ),
                          if (owners.isEmpty && !isGuest) ...[
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: () => showAddOwnerDialog(context, ref),
                              icon: const Icon(Icons.add, size: 17),
                              label: const Text('Add First Owner'),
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
                    void openMobileKhata(OwnerLedgerSummary owner) {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => DraggableScrollableSheet(
                          initialChildSize: 0.85,
                          minChildSize: 0.5,
                          maxChildSize: 0.95,
                          expand: false,
                          builder: (_, ctrl) => _OwnerKhataPanel(
                            initialOwner: owner,
                            initialAllOwners: activeOwners,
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
                        final owner = filtered[idx];
                        final isExpanded = _expandedOwnerId == owner.id;
                        return _OwnerCardWithDropdown(
                          owner: owner,
                          selected: isDesktop && owner.id == selected?.id,
                          expanded: isExpanded,
                          isDesktop: isDesktop,
                          onTap: () => setState(() {
                            _selectedOwnerId = owner.id;
                            _expandedOwnerId = isExpanded ? null : owner.id;
                          }),
                          onCloseDropdown: () =>
                              setState(() => _expandedOwnerId = null),
                          onOpenMobileKhata: isDesktop
                              ? null
                              : () => openMobileKhata(owner),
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
                              child: _OwnerKhataPanel(
                                initialOwner: selected,
                                initialAllOwners: activeOwners,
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

Future<void> _confirmToggleOwnerActive(
  BuildContext context,
  WidgetRef ref,
  OwnerLedgerSummary owner,
) async {
  final nextActive = !owner.isActive;
  final verb = nextActive ? 'Reactivate' : 'Deactivate';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('$verb ${owner.name}?'),
      content: Text(
        nextActive
            ? 'Reactivating ${owner.name} restores them to active owner salary splits and transfer options. Historical transactions stay intact.'
            : 'Deactivating ${owner.name} pauses their inclusion in automatic equal salary splits. All historical transactions, balances & audits remain 100% unchanged.',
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
    await ref.read(unifiedRepositoryProvider).setOwnerActive(
          ownerId: owner.id,
          isActive: nextActive,
        );
    invalidateAllUnifiedProviders(ref.invalidate);
  }
}

class _OwnerCardWithDropdown extends ConsumerWidget {
  const _OwnerCardWithDropdown({
    required this.owner,
    required this.selected,
    required this.expanded,
    required this.isDesktop,
    required this.onTap,
    required this.onCloseDropdown,
    this.onOpenMobileKhata,
  });

  final OwnerLedgerSummary owner;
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
        _OwnerCard(
          owner: owner,
          selected: selected,
          expanded: expanded,
          onTap: onTap,
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: expanded
              ? _FloatingOwnerDropdown(
                  owner: owner,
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

class _OwnerCard extends StatelessWidget {
  const _OwnerCard({
    required this.owner,
    required this.selected,
    required this.expanded,
    required this.onTap,
  });

  final OwnerLedgerSummary owner;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final pos = owner.currentBalancePaisa >= 0;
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
                backgroundColor: !owner.isActive
                    ? p.textMuted
                    : (p.isDark ? p.surfaceAlt : SksColors.inkNavy),
                foregroundColor: const Color(0xFFFFFFFF),
                child: Text(owner.name.characters.first.toUpperCase()),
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
                            owner.name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: owner.isActive
                                  ? p.textPrimary
                                  : p.textSecondary,
                            ),
                          ),
                        ),
                        if (!owner.isActive) ...[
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
                    if (owner.phone != null)
                      Text(owner.phone!,
                          style: TextStyle(fontSize: 12, color: p.textMuted)),
                    const SizedBox(height: 4),
                    Text(
                      'Given (Deposit): ${owner.deposited.format()} • Taken (Withdraw): ${owner.lifetimeWithdrawn.format()}${owner.totalDirectSpendPaisa > 0 ? ' • Co. Spend: ${owner.directSpend.format()}' : ''} • Prev: ${owner.previousNet.format(showPlusSign: true)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: p.textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'BALANCE',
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
                        owner.currentBalance.format(showPlusSign: true),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: pos ? p.positive : p.negative,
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

class _FloatingOwnerDropdown extends ConsumerWidget {
  const _FloatingOwnerDropdown({
    required this.owner,
    required this.isDesktop,
    required this.onClose,
    this.onOpenKhata,
  });

  final OwnerLedgerSummary owner;
  final bool isDesktop;
  final VoidCallback onClose;
  final VoidCallback? onOpenKhata;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final pos = owner.currentBalancePaisa >= 0;
    final statusColor = owner.isActive ? p.positive : p.warning;

    return Container(
      margin: const EdgeInsets.only(top: 6, left: 6, right: 6, bottom: 4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        border: Border.all(color: p.brass.withValues(alpha: 0.75), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000)
                .withValues(alpha: p.isDark ? 0.45 : 0.14),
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
                Icon(Icons.account_balance_outlined, size: 16, color: p.brass),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'OWNER PROFILE DETAILS',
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
                    color: owner.isActive ? p.positiveBg : p.warningBg,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    owner.isActive ? 'ACTIVE' : 'DEACTIVATED',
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
            _OwnerLifetimeSummaryCards(owner: owner),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (ctx, c) {
                final itemW = c.maxWidth >= 620
                    ? (c.maxWidth - 24) / 3
                    : (c.maxWidth >= 380 ? (c.maxWidth - 12) / 2 : c.maxWidth);
                final fields = <(String, String, Color?)>[
                  ('Owner Name', owner.name, null),
                  ('Phone Number', owner.phone ?? '—', null),
                  ('Address', owner.address ?? '—', null),
                  (
                    'Opening Prev Balance',
                    Money(owner.openingBalancePaisa).format(showPlusSign: true),
                    null,
                  ),
                  ('Total Deposited (Given)', owner.deposited.format(), p.positive),
                  (
                    'Owner Bal Withdrawals',
                    owner.ownerBalanceWithdrawn.format(),
                    p.warning,
                  ),
                  (
                    'Company Box Withdrawals',
                    owner.companyWithdrawn.format(),
                    p.warning,
                  ),
                  (
                    'Direct Company Spend',
                    owner.directSpend.format(),
                    null,
                  ),
                  (
                    'Transfers In',
                    Money(owner.totalTransferInPaisa).format(),
                    p.positive,
                  ),
                  (
                    'Transfers Out',
                    Money(owner.totalTransferOutPaisa).format(),
                    null,
                  ),
                  (
                    'Previous Net',
                    owner.previousNet.format(showPlusSign: true),
                    null,
                  ),
                  (
                    'Current Balance',
                    owner.currentBalance.format(showPlusSign: true),
                    pos ? p.positive : p.negative,
                  ),
                  ('Notes', owner.notes ?? '—', null),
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
                    label: const Text('Transactions & Khata'),
                  ),
                if (!isGuest) ...[
                  OutlinedButton.icon(
                    onPressed: () => showEditOwnerProfileDialog(
                      context,
                      ref,
                      owner: owner,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit Info'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _confirmToggleOwnerActive(context, ref, owner),
                    icon: Icon(
                      owner.isActive
                          ? Icons.pause_circle_outline
                          : Icons.play_circle_outline,
                      size: 15,
                    ),
                    label: Text(owner.isActive ? 'Deactivate' : 'Reactivate'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.negative,
                      side: BorderSide(color: p.negative.withValues(alpha: 0.5)),
                    ),
                    onPressed: () => showVerifyTotpDeleteDialog(
                      context,
                      ref,
                      entityType: 'owner_person',
                      entryId: owner.id,
                      entryTitle: '${owner.name} (Owner)',
                      amountText:
                          'Balance: ${owner.currentBalance.format(showPlusSign: true)} • Deposited: ${owner.deposited.format()}',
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

class _OwnerKhataPanel extends ConsumerWidget {
  const _OwnerKhataPanel({
    required this.initialOwner,
    required this.initialAllOwners,
    this.scrollController,
  });

  final OwnerLedgerSummary initialOwner;
  final List<OwnerLedgerSummary> initialAllOwners;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final liveOwners = ref.watch(ownerSummariesProvider).asData?.value;
    final owner = liveOwners == null
        ? initialOwner
        : liveOwners.firstWhere(
            (o) => o.id == initialOwner.id,
            orElse: () => initialOwner,
          );
    final allOwners = liveOwners == null
        ? initialAllOwners
        : liveOwners.where((o) => o.isActive).toList();
    final txnsAsync = ref.watch(ownerTxnsProvider(owner.id));
    final txns = txnsAsync.asData?.value ?? const <OwnerTxn>[];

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
                    owner.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  if (owner.phone != null || owner.address != null)
                    Text(
                      [
                        if (owner.phone != null) owner.phone!,
                        if (owner.address != null) owner.address!,
                      ].join(' • '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            Text(
              owner.currentBalance.format(showPlusSign: true),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: owner.currentBalancePaisa >= 0
                    ? p.positive
                    : p.negative,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _OwnerLifetimeSummaryCards(owner: owner),
        const SizedBox(height: 12),
        if (!isGuest)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.positive,
                  foregroundColor: const Color(0xFFFFFFFF),
                ),
                onPressed: () => showOwnerTxnDialog(
                  context,
                  ref,
                  owner: owner,
                  initialType: 'deposit',
                ),
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: const Text('+ Deposit'),
              ),
              OutlinedButton.icon(
                onPressed: () => showOwnerTxnDialog(
                  context,
                  ref,
                  owner: owner,
                  initialType: 'withdraw',
                ),
                icon: const Icon(Icons.remove_circle_outline, size: 16),
                label: const Text('− Withdraw'),
              ),
              OutlinedButton.icon(
                onPressed: () => showOwnerTransferDialog(
                  context,
                  ref,
                  fromOwner: owner,
                  allOwners: allOwners,
                ),
                icon: const Icon(Icons.swap_horiz_outlined, size: 16),
                label: const Text('Transfer'),
              ),
              OutlinedButton.icon(
                onPressed: () => showOwnerTxnDialog(
                  context,
                  ref,
                  owner: owner,
                  initialType: 'previous_receivable',
                ),
                icon: const Icon(Icons.history_outlined, size: 16),
                label: const Text('+ Previous Due'),
              ),
              OutlinedButton.icon(
                onPressed: () => showEditOwnerProfileDialog(
                  context,
                  ref,
                  owner: owner,
                ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit Info'),
              ),
              OutlinedButton.icon(
                onPressed: () => _confirmToggleOwnerActive(context, ref, owner),
                icon: Icon(
                  owner.isActive
                      ? Icons.pause_circle_outline
                      : Icons.play_circle_outline,
                  size: 16,
                ),
                label: Text(owner.isActive ? 'Deactivate' : 'Reactivate'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.negative,
                  side: BorderSide(color: p.negative.withValues(alpha: 0.5)),
                ),
                onPressed: () => showVerifyTotpDeleteDialog(
                  context,
                  ref,
                  entityType: 'owner_person',
                  entryId: owner.id,
                  entryTitle: '${owner.name} (Owner)',
                  amountText:
                      'Balance: ${owner.currentBalance.format(showPlusSign: true)} • Deposited: ${owner.deposited.format()}',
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
                    'Read-Only Guest View • Transactions & edits disabled',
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
          'TRANSACTION HISTORY (${txns.length})',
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
          const Text('No entries recorded yet.')
        else
          for (final t in txns)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                title: Text(t.title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${t.txDate} • ${t.txType.replaceAll('_', ' ')}${t.txType == 'withdraw' ? ' (${t.paymentSource == 'company_box' ? 'Company Box' : 'Owner Bal'})' : ''}${t.notes != null ? ' • ${t.notes}' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t.isCredit
                          ? '+${t.amount.format()}'
                          : '−${t.amount.format()}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: t.isCredit ? p.positive : p.negative,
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
                          entityType: 'owner_txn',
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

class _OwnerLifetimeSummaryCards extends StatelessWidget {
  const _OwnerLifetimeSummaryCards({required this.owner});

  final OwnerLedgerSummary owner;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);

    Widget statCard({
      required String title,
      required String value,
      required String subtitle,
      required Color fg,
      required Color bg,
      required IconData icon,
    }) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          border: Border.all(color: fg.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: fg,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: p.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    final givenCard = statCard(
      title: 'LIFETIME GIVEN (DEPOSITED)',
      value: owner.deposited.format(),
      subtitle: owner.totalTransferInPaisa > 0
          ? 'Capital deposits • Trans In: ${Money(owner.totalTransferInPaisa).format()}'
          : 'Total cash deposited all-time',
      fg: p.positive,
      bg: p.positiveBg,
      icon: Icons.south_west_rounded,
    );

    final takenCard = statCard(
      title: 'LIFETIME TAKEN (WITHDRAWN)',
      value: owner.lifetimeWithdrawn.format(),
      subtitle:
          'Own Bal: ${owner.ownerBalanceWithdrawn.format()} • Co. Box: ${owner.companyWithdrawn.format()}',
      fg: p.negative,
      bg: p.negativeBg,
      icon: Icons.north_east_rounded,
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 320) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: givenCard),
              const SizedBox(width: 10),
              Expanded(child: takenCard),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            givenCard,
            const SizedBox(height: 8),
            takenCard,
          ],
        );
      },
    );
  }
}
