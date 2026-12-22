import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/auth/auth_models.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../workforce/domain/workforce_models.dart';
import '../../../workforce/presentation/widgets/payroll_dialogs.dart';
import '../../../workforce/presentation/workforce_providers.dart';
import '../../domain/ledger_models.dart';
import '../ledger_providers.dart';
import '../widgets/attribution_chip.dart';
import '../widgets/wallet_and_settlement_dialogs.dart';

class PeopleDirectoryView extends ConsumerWidget {
  const PeopleDirectoryView({
    super.key,
    required this.roleFilter,
  });

  final AppRole roleFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profilesAsync =
        ref.watch(directoryProfilesProvider(roleFilter.dbValue));
    final ownersAsync = roleFilter == AppRole.owner
        ? ref.watch(ownerPositionsProvider)
        : null;
    final staffFinAsync = roleFilter != AppRole.owner
        ? ref.watch(staffFinancialsProvider)
        : null;
    final wallets =
        ref.watch(walletsProvider).asData?.value ?? const <WalletBalance>[];
    final authState = ref.watch(authControllerProvider);
    final currentUserId =
        authState is AuthAuthenticated ? authState.profile.id : '';
    final isManager =
        authState is AuthAuthenticated && authState.profile.role == AppRole.manager;

    final profiles = profilesAsync.asData?.value ?? const <UserProfile>[];
    final owners = ownersAsync?.asData?.value ?? const <OwnerPosition>[];
    final ownerPosMap = <String, OwnerPosition>{
      for (final o in owners) o.ownerId: o,
    };
    final staffFinList =
        staffFinAsync?.asData?.value ?? const <StaffFinancialSummary>[];
    final staffFinMap = <String, StaffFinancialSummary>{
      for (final s in staffFinList) s.profileId: s,
    };

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (roleFilter == AppRole.owner) ...[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: owners.isEmpty
                    ? null
                    : () => showEditEquitySharesDialog(
                          context,
                          ref,
                          owners: owners,
                        ),
                icon: const Icon(Icons.percent, size: 16),
                label: const Text('Configure Equity %'),
              ),
              OutlinedButton.icon(
                onPressed: () => showRecordSettlementDialog(
                  context,
                  ref,
                  owners: owners,
                  wallets: wallets,
                ),
                icon: const Icon(Icons.handshake_outlined, size: 16),
                label: const Text('Capital / Partner Settlement'),
              ),
              OutlinedButton.icon(
                onPressed: owners.isEmpty
                    ? null
                    : () => showRecordDrawingDialog(
                          context,
                          ref,
                          owners: owners,
                          wallets: wallets,
                          currentUserId: currentUserId,
                        ),
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 16),
                label: const Text('Owner Drawing'),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (profilesAsync.isLoading) const LinearProgressIndicator(),
        if (profiles.isEmpty && !profilesAsync.isLoading)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No ${roleFilter.dbValue} profiles provisioned yet. Super Admin creates staff/managers/owners from the Web Control Center.',
              ),
            ),
          )
        else
          for (final p in profiles)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                onTap: roleFilter != AppRole.owner && staffFinMap[p.id] != null
                    ? () => showStaffProfileSheet(
                          context,
                          ref,
                          summary: staffFinMap[p.id]!,
                          wallets: wallets,
                          currentUserId: currentUserId,
                          isManager: isManager,
                        )
                    : null,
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
                                  '${p.fullName} (${p.staffCode})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '${p.designation ?? formatRoleShort(p.role.dbValue)} • ${p.email}${p.phone != null ? ' • ${p.phone}' : ''}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: SksColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusBadge(status: p.status),
                        ],
                      ),
                      if (roleFilter == AppRole.owner &&
                          ownerPosMap[p.id] != null) ...[
                        const Divider(height: 16),
                        _OwnerInlineStats(pos: ownerPosMap[p.id]!),
                      ] else if (staffFinMap[p.id] != null) ...[
                        const Divider(height: 16),
                        _StaffInlineStats(fin: staffFinMap[p.id]!),
                      ],
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _OwnerInlineStats extends StatelessWidget {
  const _OwnerInlineStats({required this.pos});
  final OwnerPosition pos;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      children: [
        _StatItem('Equity', '${pos.equityPercent.toStringAsFixed(2)}%'),
        _StatItem('Capital In', Money(pos.capitalInvestedPaisa).format()),
        _StatItem('Profit Credited', Money(pos.totalProfitCreditedPaisa).format()),
        _StatItem('Drawings', Money(pos.totalDrawingsPaisa).format()),
        _StatItem('Split Q_i', pos.q.format(showPlusSign: true)),
        _StatItem('Net (Q+B)', pos.net.format(showPlusSign: true)),
      ],
    );
  }
}

class _StaffInlineStats extends StatelessWidget {
  const _StaffInlineStats({required this.fin});
  final StaffFinancialSummary fin;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      children: [
        _StatItem('Present Salary', fin.currentMonthlyRate.format()),
        _StatItem(
          'Last Salary',
          fin.lastSalaryCash != null ? fin.lastSalaryCash!.format() : 'None',
        ),
        _StatItem('Total Earned', fin.totalEarned.format()),
        _StatItem('Remaining Advance', fin.remainingAdvance.format()),
        _StatItem('Payable', fin.payable.format()),
      ],
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
