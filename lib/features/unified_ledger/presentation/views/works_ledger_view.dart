import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';
import '../widgets/unified_dialogs.dart';

class WorksLedgerView extends ConsumerStatefulWidget {
  const WorksLedgerView({super.key});

  @override
  ConsumerState<WorksLedgerView> createState() => _WorksLedgerViewState();
}

class _WorksLedgerViewState extends ConsumerState<WorksLedgerView> {
  final _searchCtrl = TextEditingController();
  String _statusFilter = 'all';
  String? _selectedWorkId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final worksAsync = ref.watch(worksSummariesProvider);
    final allWorks = worksAsync.asData?.value ?? const <WorkLedgerSummary>[];
    final owners =
        ref.watch(ownerSummariesProvider).asData?.value ??
            const <OwnerLedgerSummary>[];

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = allWorks.where((w) {
      if (_statusFilter != 'all' && w.status != _statusFilter) return false;
      if (q.isNotEmpty &&
          !w.title.toLowerCase().contains(q) &&
          !(w.clientName?.toLowerCase().contains(q) ?? false) &&
          !(w.clientPhone?.toLowerCase().contains(q) ?? false) &&
          !(w.clientAddress?.toLowerCase().contains(q) ?? false) &&
          !w.workCode.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    final selected = filtered.isEmpty
        ? null
        : filtered.firstWhere(
            (w) => w.id == _selectedWorkId,
            orElse: () => filtered.first,
          );

    final totalContract =
        allWorks.fold<int>(0, (s, w) => s + w.contractAmountPaisa);
    final totalCost = allWorks.fold<int>(0, (s, w) => s + w.totalExpensePaisa);
    final totalProfit = allWorks.fold<int>(0, (s, w) => s + w.netProfitPaisa);
    final totalDue = allWorks.fold<int>(
      0,
      (s, w) => s + (w.clientDuePaisa > 0 ? w.clientDuePaisa : 0),
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search, size: 18),
                        hintText: "Search work's / client...",
                      ),
                    ),
                  ),
                  DropdownButton<String>(
                    value: _statusFilter,
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All Status')),
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(
                        value: 'completed',
                        child: Text('Completed'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _statusFilter = v);
                    },
                  ),
                ],
              ),
              if (!isGuest)
                FilledButton.icon(
                  onPressed: () =>
                      showCreateWorkDialog(context, ref, owners: owners),
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('Add Work'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          color: p.surfaceAlt,
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _TopSummaryChip('WORKS', '${allWorks.length}', p.accentInk),
              _TopSummaryChip(
                  'CONTRACT', Money(totalContract).format(), p.accentInk),
              _TopSummaryChip(
                  'WORK COST', Money(totalCost).format(), p.warning),
              _TopSummaryChip(
                'NET PROFIT',
                Money(totalProfit).format(showPlusSign: true),
                totalProfit >= 0 ? p.positive : p.negative,
              ),
              _TopSummaryChip(
                'CLIENT DUE',
                Money(totalDue).format(),
                totalDue > 0 ? p.warning : p.positive,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (worksAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: filtered.isEmpty && !worksAsync.isLoading
              ? Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.work_outline, size: 40, color: p.brass),
                          const SizedBox(height: 10),
                          const Text(
                            "No Work's Found",
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Enter a contract amount, optional client advance, and expenses to auto-calculate net profit.',
                            textAlign: TextAlign.center,
                          ),
                          if (!isGuest) ...[
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: () => showCreateWorkDialog(
                                context,
                                ref,
                                owners: owners,
                              ),
                              icon: const Icon(Icons.add, size: 17),
                              label: const Text('Add First Work'),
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
                    if (isDesktop) {
                      return Row(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(16),
                              child: LayoutBuilder(
                                builder: (ctx, box) {
                                  final twoCols = box.maxWidth >= 660;
                                  final w = twoCols
                                      ? (box.maxWidth - 12) / 2
                                      : box.maxWidth;
                                  return Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    children: [
                                      for (final work in filtered)
                                        SizedBox(
                                          width: w,
                                          child: _WorkBiteTile(
                                            work: work,
                                            owners: owners,
                                            selected: work.id == selected?.id,
                                            onSelect: () => setState(
                                                () => _selectedWorkId = work.id),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                          if (selected != null)
                            Container(
                              width: 440,
                              decoration: BoxDecoration(
                                color: p.surface,
                                border: Border(
                                  left: BorderSide(color: p.border),
                                ),
                              ),
                              child: _WorkKhataPanel(
                                initialWork: selected,
                                initialOwners: owners,
                              ),
                            ),
                        ],
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final w = filtered[idx];
                        return _WorkBiteTile(
                          work: w,
                          owners: owners,
                          selected: false,
                          onSelect: () {
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => DraggableScrollableSheet(
                                initialChildSize: 0.85,
                                minChildSize: 0.5,
                                maxChildSize: 0.95,
                                expand: false,
                                builder: (_, ctrl) => _WorkKhataPanel(
                                  initialWork: w,
                                  initialOwners: owners,
                                  scrollController: ctrl,
                                ),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _TopSummaryChip extends StatelessWidget {
  const _TopSummaryChip(this.label, this.val, this.color);
  final String label;
  final String val;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: p.textMuted,
            ),
          ),
          Text(
            val,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkBiteTile extends ConsumerWidget {
  const _WorkBiteTile({
    required this.work,
    required this.owners,
    required this.selected,
    required this.onSelect,
  });

  final WorkLedgerSummary work;
  final List<OwnerLedgerSummary> owners;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final profitPos = work.netProfitPaisa >= 0;

    return Card(
      elevation: selected ? 3 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        side: BorderSide(
          color: selected ? p.brass : p.border,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          work.workCode,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: p.brass,
                          ),
                        ),
                        Text(
                          work.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: work.isCompleted ? p.positiveBg : p.surfaceAlt,
                      borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                      border: Border.all(
                        color: work.isCompleted
                            ? p.positive.withValues(alpha: 0.4)
                            : p.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (work.isCompleted) ...[
                          Icon(Icons.lock_outline, size: 11, color: p.positive),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          work.isCompleted ? 'COMPLETED' : 'ACTIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: work.isCompleted ? p.positive : p.accentInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isGuest) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Delete work (Google Authenticator)',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon:
                          Icon(Icons.delete_outline, size: 18, color: p.negative),
                      onPressed: () => showVerifyTotpDeleteDialog(
                        context,
                        ref,
                        entityType: 'work',
                        entryId: work.id,
                        entryTitle: '${work.workCode} • ${work.title}',
                        amountText: work.contractAmount.format(),
                      ),
                    ),
                  ],
                ],
              ),
              if (work.clientName != null ||
                  work.clientPhone != null ||
                  work.clientAddress != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          if (work.clientName != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.person_outline,
                                    size: 13, color: p.textMuted),
                                const SizedBox(width: 4),
                                Text(
                                  work.clientName!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          if (work.clientPhone != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.phone_outlined,
                                    size: 13, color: p.textMuted),
                                const SizedBox(width: 4),
                                Text(
                                  work.clientPhone!,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      if (work.clientAddress != null) ...[
                        const SizedBox(height: 3),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(Icons.location_on_outlined,
                                  size: 13, color: p.textMuted),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                work.clientAddress!,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: p.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _MiniKV(
                          'Contract', work.contractAmount.format(), p.accentInk),
                    ),
                    Expanded(
                      child: _MiniKV(
                          'Cost', work.totalExpense.format(), p.warning),
                    ),
                    Expanded(
                      child: _MiniKV(
                        'Client Due',
                        work.clientDue.format(),
                        work.clientDuePaisa > 0 ? p.warning : p.positive,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: profitPos ? p.positiveBg : p.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Auto Profit (Contract − Cost)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: profitPos ? p.positive : p.negative,
                        ),
                      ),
                    ),
                    Text(
                      work.netProfit.format(showPlusSign: true),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: profitPos ? p.positive : p.negative,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (work.isCompleted)
                Row(
                  children: [
                    Icon(Icons.lock_outline, size: 13, color: p.textMuted),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'Completed & locked (edits disabled)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                      ),
                    ),
                  ],
                )
              else if (!isGuest)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () =>
                          showEditWorkDialog(context, ref, work: work),
                      icon: const Icon(Icons.edit_outlined, size: 14),
                      label: const Text('Edit Contract'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showWorkTxnDialog(
                        context,
                        ref,
                        work: work,
                        owners: owners,
                        initialType: 'work_expense',
                      ),
                      icon: const Icon(Icons.add_card_outlined, size: 14),
                      label: const Text('+ Expense'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showWorkTxnDialog(
                        context,
                        ref,
                        work: work,
                        owners: owners,
                        initialType: 'client_payment',
                      ),
                      icon: const Icon(Icons.payments_outlined, size: 14),
                      label: const Text('+ Collect'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showWorkTxnDialog(
                        context,
                        ref,
                        work: work,
                        owners: owners,
                        initialType: 'previous_client_due',
                      ),
                      icon: const Icon(Icons.history_outlined, size: 14),
                      label: const Text('+ Prev Due'),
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

class _MiniKV extends StatelessWidget {
  const _MiniKV(this.k, this.v, this.c);
  final String k;
  final String v;
  final Color c;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: TextStyle(fontSize: 10, color: p.textMuted)),
        Text(
          v,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: c,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _WorkKhataPanel extends ConsumerWidget {
  const _WorkKhataPanel({
    required this.initialWork,
    required this.initialOwners,
    this.scrollController,
  });

  final WorkLedgerSummary initialWork;
  final List<OwnerLedgerSummary> initialOwners;
  final ScrollController? scrollController;

  Future<void> _confirmCompleteWork(
    BuildContext context,
    WidgetRef ref,
    WorkLedgerSummary work,
  ) async {
    final codeCtrl = TextEditingController();
    String? error;
    var saving = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          Future<void> submit() async {
            final code = codeCtrl.text.trim();
            if (!RegExp(r'^\d{6}$').hasMatch(code)) {
              setState(
                () => error = 'Enter a valid 6-digit Google Authenticator code.',
              );
              return;
            }
            setState(() {
              saving = true;
              error = null;
            });
            try {
              await ref.read(unifiedRepositoryProvider).setWorkStatus(
                    work.id,
                    'completed',
                    totpCode: code,
                  );
              invalidateAllUnifiedProviders(ref.invalidate);
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            } catch (e) {
              setState(() {
                saving = false;
                error = e.toString();
              });
            }
          }

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.lock_outline, size: 20),
                SizedBox(width: 8),
                Expanded(child: Text('Complete & Lock Work?')),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Mark "${work.title}" (${work.workCode}) as Completed?\n\nOnce completed, this work, its contract money, and its entries cannot be edited.',
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: TextStyle(
                        color: SksPalette.of(ctx).negative,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('settlement_totp_field'),
                    controller: codeCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => saving ? null : submit(),
                    decoration: const InputDecoration(
                      labelText: '6-Digit Google Authenticator Code *',
                      hintText: '123456',
                      prefixIcon: Icon(Icons.verified_user_outlined, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving ? null : submit,
                child: Text(saving ? 'Verifying...' : 'Verify & Complete'),
              ),
            ],
          );
        },
      ),
    );
    codeCtrl.dispose();
    if (confirmed == true) {
      invalidateAllUnifiedProviders(ref.invalidate);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final liveWorks = ref.watch(worksSummariesProvider).asData?.value;
    final work = liveWorks == null
        ? initialWork
        : liveWorks.firstWhere(
            (w) => w.id == initialWork.id,
            orElse: () => initialWork,
          );
    final owners =
        ref.watch(ownerSummariesProvider).asData?.value ?? initialOwners;
    final txnsAsync = ref.watch(workTxnsProvider(work.id));
    final txns = txnsAsync.asData?.value ?? const <WorkTxn>[];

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
                  Text('${work.workCode} • ${work.title}',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    'Date: ${work.workDate}${work.clientName != null ? ' • ${work.clientName}' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (work.isCompleted)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: p.positiveBg,
                      borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                      border:
                          Border.all(color: p.positive.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_outline, size: 13, color: p.positive),
                        const SizedBox(width: 4),
                        Text(
                          'LOCKED',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: p.positive,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (!isGuest)
                  OutlinedButton.icon(
                    onPressed: () => _confirmCompleteWork(context, ref, work),
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('Complete'),
                  ),
                if (!isGuest) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Delete work (Google Authenticator)',
                    icon:
                        Icon(Icons.delete_outline, size: 20, color: p.negative),
                    onPressed: () => showVerifyTotpDeleteDialog(
                      context,
                      ref,
                      entityType: 'work',
                      entryId: work.id,
                      entryTitle: '${work.workCode} • ${work.title}',
                      amountText: work.contractAmount.format(),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: p.surfaceAlt,
            borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CLIENT INFORMATION',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: p.textMuted,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Client: ${work.clientName ?? 'Not specified'}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              if (work.clientPhone != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Phone: ${work.clientPhone!}',
                  style: TextStyle(fontSize: 12, color: p.textSecondary),
                ),
              ],
              if (work.clientAddress != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Address: ${work.clientAddress!}',
                  style: TextStyle(fontSize: 12, color: p.textSecondary),
                ),
              ],
              if (work.notes != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Notes: ${work.notes!}',
                  style: TextStyle(fontSize: 12, color: p.textSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!work.isCompleted && !isGuest) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => showEditWorkDialog(context, ref, work: work),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit Contract'),
              ),
              FilledButton.icon(
                onPressed: () => showWorkTxnDialog(
                  context,
                  ref,
                  work: work,
                  owners: owners,
                  initialType: 'work_expense',
                ),
                icon: const Icon(Icons.add_card_outlined, size: 16),
                label: const Text('+ Add Expense'),
              ),
              OutlinedButton.icon(
                onPressed: () => showWorkTxnDialog(
                  context,
                  ref,
                  work: work,
                  owners: owners,
                  initialType: 'client_payment',
                ),
                icon: const Icon(Icons.payments_outlined, size: 16),
                label: const Text('+ Receive Cash'),
              ),
              OutlinedButton.icon(
                onPressed: () => showWorkTxnDialog(
                  context,
                  ref,
                  work: work,
                  owners: owners,
                  initialType: 'previous_client_due',
                ),
                icon: const Icon(Icons.history_outlined, size: 16),
                label: const Text('+ Prev Due'),
              ),
            ],
          ),
        ] else if (work.isCompleted)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_outlined, size: 16, color: p.positive),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'This work is Completed. Contract amount and entries are permanently locked.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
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
                    'Read-Only Guest View • Work edits & entries disabled',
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
          'WORK EXPENSES & COLLECTIONS (${txns.length})',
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
          const Text('No work expenses or collections recorded yet.')
        else
          for (final t in txns)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                title: Text(t.title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${t.txDate} • ${t.txType.replaceAll('_', ' ')}${t.category != null ? ' • ${t.category}' : ''} • ${t.paymentSource.replaceAll('_', ' ')}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t.txType == 'client_payment'
                          ? '+${t.amount.format()}'
                          : '−${t.amount.format()}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: t.txType == 'client_payment'
                            ? p.positive
                            : p.negative,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (!work.isCompleted && !isGuest)
                      IconButton(
                        tooltip: 'Delete entry (Google Authenticator)',
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => showVerifyTotpDeleteDialog(
                          context,
                          ref,
                          entityType: 'work_txn',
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
