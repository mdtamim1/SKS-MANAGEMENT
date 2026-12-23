import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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

  @override
  Widget build(BuildContext context) {
    final ownersAsync = ref.watch(ownerSummariesProvider);
    final owners = ownersAsync.asData?.value ?? const <OwnerLedgerSummary>[];
    final totalBalance =
        owners.fold<int>(0, (s, o) => s + o.currentBalancePaisa);

    final selected = owners.isEmpty
        ? null
        : owners.firstWhere(
            (o) => o.id == _selectedOwnerId,
            orElse: () => owners.first,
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
                  color: totalBalance >= 0
                      ? SksColors.positiveBg
                      : SksColors.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                  border: Border.all(
                    color: (totalBalance >= 0
                            ? SksColors.positive
                            : SksColors.negative)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'OVERALL OWNERS BALANCE (${owners.length})',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: SksColors.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      Money(totalBalance).format(showPlusSign: true),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: totalBalance >= 0
                            ? SksColors.positive
                            : SksColors.negative,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => showAddOwnerDialog(context, ref),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add Owner'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (ownersAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: owners.isEmpty && !ownersAsync.isLoading
              ? Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.account_balance_outlined,
                              size: 40, color: SksColors.brass),
                          const SizedBox(height: 10),
                          const Text(
                            'No Owners Added Yet',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Tap "Add Owner" to add an owner ledger and track their balance.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => showAddOwnerDialog(context, ref),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('Add First Owner'),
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
                              itemCount: owners.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) => _OwnerCard(
                                owner: owners[idx],
                                selected: owners[idx].id == selected?.id,
                                onTap: () => setState(
                                    () => _selectedOwnerId = owners[idx].id),
                              ),
                            ),
                          ),
                          if (selected != null)
                            Container(
                              width: 430,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surface,
                                border: Border(
                                  left: BorderSide(
                                      color: Theme.of(context).dividerColor),
                                ),
                              ),
                              child: _OwnerKhataPanel(owner: selected),
                            ),
                        ],
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: owners.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) => _OwnerCard(
                        owner: owners[idx],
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
                              builder: (_, ctrl) => _OwnerKhataPanel(
                                owner: owners[idx],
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

class _OwnerCard extends StatelessWidget {
  const _OwnerCard({
    required this.owner,
    required this.selected,
    required this.onTap,
  });

  final OwnerLedgerSummary owner;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pos = owner.currentBalancePaisa >= 0;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        side: BorderSide(
          color: selected ? SksColors.brass : Theme.of(context).dividerColor,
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
                backgroundColor: SksColors.inkNavy,
                foregroundColor: const Color(0xFFFFFFFF),
                child: Text(owner.name.characters.first.toUpperCase()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      owner.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    if (owner.phone != null)
                      Text(owner.phone!,
                          style: const TextStyle(
                              fontSize: 12, color: SksColors.textMuted)),
                    const SizedBox(height: 4),
                    Text(
                      'Deposit: ${owner.deposited.format()} • Withdraw/Spend: ${owner.withdrawn.format()} • Prev: ${owner.previousNet.format(showPlusSign: true)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: SksColors.textSecondary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'BALANCE',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: SksColors.textMuted,
                    ),
                  ),
                  Text(
                    owner.currentBalance.format(showPlusSign: true),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: pos ? SksColors.positive : SksColors.negative,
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

class _OwnerKhataPanel extends ConsumerWidget {
  const _OwnerKhataPanel({
    required this.owner,
    this.scrollController,
  });

  final OwnerLedgerSummary owner;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                  if (owner.phone != null)
                    Text(owner.phone!,
                        style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Text(
              owner.currentBalance.format(showPlusSign: true),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: owner.currentBalancePaisa >= 0
                    ? SksColors.positive
                    : SksColors.negative,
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
              style: FilledButton.styleFrom(backgroundColor: SksColors.positive),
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
              onPressed: () => showOwnerTxnDialog(
                context,
                ref,
                owner: owner,
                initialType: 'previous_receivable',
              ),
              icon: const Icon(Icons.history_outlined, size: 16),
              label: const Text('+ Previous Due'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'TRANSACTION HISTORY (${txns.length})',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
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
                  '${t.txDate} • ${t.txType.replaceAll('_', ' ')}${t.notes != null ? ' • ${t.notes}' : ''}',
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
                        color: t.isCredit
                            ? SksColors.positive
                            : SksColors.negative,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete entry',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () async {
                        await ref
                            .read(unifiedRepositoryProvider)
                            .deleteOwnerTxn(t.id);
                        invalidateAllUnifiedProviders(ref.invalidate);
                      },
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
