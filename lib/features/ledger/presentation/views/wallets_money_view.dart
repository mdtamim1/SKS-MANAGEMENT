import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/sks_tokens.dart';
import '../../domain/ledger_models.dart';
import '../ledger_providers.dart';
import '../widgets/wallet_and_settlement_dialogs.dart';

class WalletsMoneyView extends ConsumerStatefulWidget {
  const WalletsMoneyView({super.key, required this.isManager});
  final bool isManager;

  @override
  ConsumerState<WalletsMoneyView> createState() => _WalletsMoneyViewState();
}

class _WalletsMoneyViewState extends ConsumerState<WalletsMoneyView> {
  String? _selectedWalletId;

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(walletsProvider);
    final entriesAsync = ref.watch(walletEntriesProvider(_selectedWalletId));
    final owners =
        ref.watch(ownerPositionsProvider).asData?.value ?? const <OwnerPosition>[];

    final wallets = walletsAsync.asData?.value ?? const <WalletBalance>[];
    final entries = entriesAsync.asData?.value ?? const <WalletEntryRecord>[];
    final walletNameMap = <String, String>{
      for (final w in wallets) w.walletId: w.name,
    };

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!widget.isManager || wallets.length > 1)
              FilledButton.icon(
                onPressed: () => showWalletTransferDialog(
                  context,
                  ref,
                  wallets: wallets,
                ),
                icon: const Icon(Icons.swap_horiz, size: 16),
                label: const Text('Transfer Between Wallets'),
              ),
            if (!widget.isManager)
              OutlinedButton.icon(
                onPressed: () => showRecordSettlementDialog(
                  context,
                  ref,
                  owners: owners,
                  wallets: wallets,
                  initialTxType: 'capital_deposit',
                ),
                icon: const Icon(Icons.add_card_outlined, size: 16),
                label: const Text('Owner Capital Deposit'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (walletsAsync.isLoading) const LinearProgressIndicator(),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final w in wallets)
              SizedBox(
                width: 230,
                child: Card(
                  color: _selectedWalletId == w.walletId
                      ? SksColors.inkNavy
                      : null,
                  child: InkWell(
                    onTap: () => setState(() {
                      _selectedWalletId =
                          _selectedWalletId == w.walletId ? null : w.walletId;
                    }),
                    borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.name.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _selectedWalletId == w.walletId
                                  ? SksColors.brassDark
                                  : SksColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            w.balance.format(),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: _selectedWalletId == w.walletId
                                  ? const Color(0xFFFFFFFF)
                                  : null,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _selectedWalletId == w.walletId
                                ? 'Filtered (tap to show all)'
                                : w.walletType.replaceAll('_', ' '),
                            style: TextStyle(
                              fontSize: 11,
                              color: _selectedWalletId == w.walletId
                                  ? SksColors.textSecondaryDark
                                  : SksColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          _selectedWalletId == null
              ? 'CHRONOLOGICAL WALLET LEDGER (ALL ACCESSIBLE WALLETS)'
              : 'WALLET LEDGER • ${walletNameMap[_selectedWalletId] ?? ''}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (entriesAsync.isLoading)
          const LinearProgressIndicator()
        else if (entries.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No wallet transactions posted yet.'),
            ),
          )
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Wallet')),
                  DataColumn(label: Text('Source')),
                  DataColumn(label: Text('Description')),
                  DataColumn(label: Text('Signed Amount'), numeric: true),
                ],
                rows: [
                  for (final e in entries)
                    DataRow(
                      cells: [
                        DataCell(Text(e.entryDate)),
                        DataCell(Text(walletNameMap[e.walletId] ?? e.walletId)),
                        DataCell(Text(e.sourceType.replaceAll('_', ' '))),
                        DataCell(Text(e.description)),
                        DataCell(
                          Text(
                            e.signedAmount.format(showPlusSign: true),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: e.direction == 'in'
                                  ? SksColors.positive
                                  : SksColors.negative,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
