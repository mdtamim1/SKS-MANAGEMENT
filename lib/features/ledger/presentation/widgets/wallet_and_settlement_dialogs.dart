import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/ledger_models.dart';
import '../ledger_providers.dart';

Future<bool> showWalletTransferDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<WalletBalance> wallets,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _WalletTransferDialog(
      ref: ref,
      wallets: wallets.where((w) => w.isActive).toList(),
    ),
  );
  return res ?? false;
}

class _WalletTransferDialog extends StatefulWidget {
  const _WalletTransferDialog({required this.ref, required this.wallets});
  final WidgetRef ref;
  final List<WalletBalance> wallets;

  @override
  State<_WalletTransferDialog> createState() => _WalletTransferDialogState();
}

class _WalletTransferDialogState extends State<_WalletTransferDialog> {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _fromWalletId;
  String? _toWalletId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.wallets.isNotEmpty) _fromWalletId = widget.wallets.first.walletId;
    if (widget.wallets.length > 1) _toWalletId = widget.wallets[1].walletId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_fromWalletId == null || _toWalletId == null) {
      setState(() => _error = 'Select both source and destination wallets.');
      return;
    }
    if (_fromWalletId == _toWalletId) {
      setState(() => _error = 'Source and destination wallets must differ.');
      return;
    }
    int paisa;
    try {
      paisa = Money.parse(_amountCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid amount.');
      return;
    }
    if (paisa <= 0) {
      setState(() => _error = 'Transfer amount must be positive.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(ledgerRepositoryProvider).transferWallet(
            fromWalletId: _fromWalletId!,
            toWalletId: _toWalletId!,
            transferDate: _date,
            amountPaisa: paisa,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Transfer Between Wallets'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBox(message: _error!),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _fromWalletId,
                decoration: const InputDecoration(labelText: 'From Wallet *'),
                items: [
                  for (final w in widget.wallets)
                    DropdownMenuItem(
                      value: w.walletId,
                      child: Text('${w.name} (${w.balance.format()})'),
                    ),
                ],
                onChanged: (v) => setState(() => _fromWalletId = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _toWalletId,
                decoration: const InputDecoration(labelText: 'To Wallet *'),
                items: [
                  for (final w in widget.wallets)
                    DropdownMenuItem(
                      value: w.walletId,
                      child: Text('${w.name} (${w.balance.format()})'),
                    ),
                ],
                onChanged: (v) => setState(() => _toWalletId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (৳) *'),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Transfer Date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                  ),
                  child: Text(
                    '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Transferring...' : 'Execute Transfer'),
        ),
      ],
    );
  }
}

Future<bool> showRecordSettlementDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<OwnerPosition> owners,
  required List<WalletBalance> wallets,
  String initialTxType = 'partner_settlement',
  String? initialOwnerId,
  String? initialCounterpartyId,
  int? initialAmountPaisa,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _RecordSettlementDialog(
      ref: ref,
      owners: owners.where((o) => o.status == 'active').toList(),
      wallets: wallets.where((w) => w.isActive).toList(),
      initialTxType: initialTxType,
      initialOwnerId: initialOwnerId,
      initialCounterpartyId: initialCounterpartyId,
      initialAmountPaisa: initialAmountPaisa,
    ),
  );
  return res ?? false;
}

class _RecordSettlementDialog extends StatefulWidget {
  const _RecordSettlementDialog({
    required this.ref,
    required this.owners,
    required this.wallets,
    required this.initialTxType,
    this.initialOwnerId,
    this.initialCounterpartyId,
    this.initialAmountPaisa,
  });

  final WidgetRef ref;
  final List<OwnerPosition> owners;
  final List<WalletBalance> wallets;
  final String initialTxType;
  final String? initialOwnerId;
  final String? initialCounterpartyId;
  final int? initialAmountPaisa;

  @override
  State<_RecordSettlementDialog> createState() =>
      _RecordSettlementDialogState();
}

class _RecordSettlementDialogState extends State<_RecordSettlementDialog> {
  late final TextEditingController _amountCtrl;
  final _notesCtrl = TextEditingController();
  late String _txType;
  String? _ownerId;
  String? _counterpartyId;
  String? _walletId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _txType = widget.initialTxType;
    _ownerId = widget.initialOwnerId ??
        (widget.owners.isNotEmpty ? widget.owners.first.ownerId : null);
    _counterpartyId = widget.initialCounterpartyId ??
        (widget.owners.length > 1 ? widget.owners[1].ownerId : null);
    _walletId = widget.wallets.isNotEmpty ? widget.wallets.first.walletId : null;
    _amountCtrl = TextEditingController(
      text: widget.initialAmountPaisa != null
          ? (widget.initialAmountPaisa! / 100).toStringAsFixed(2)
          : '',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_ownerId == null) {
      setState(() => _error = 'Select the primary owner.');
      return;
    }
    if (_txType == 'partner_settlement' &&
        (_counterpartyId == null || _counterpartyId == _ownerId)) {
      setState(() => _error = 'Select a distinct counterparty owner.');
      return;
    }
    if (_txType != 'partner_settlement' && _walletId == null) {
      setState(() => _error = 'Select a company wallet.');
      return;
    }
    int paisa;
    try {
      paisa = Money.parse(_amountCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid amount.');
      return;
    }
    if (paisa <= 0) {
      setState(() => _error = 'Amount must be positive.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(ledgerRepositoryProvider).recordSettlement(
            txType: _txType,
            ownerId: _ownerId!,
            counterpartyOwnerId:
                _txType == 'partner_settlement' ? _counterpartyId : null,
            walletId: _txType == 'partner_settlement' ? null : _walletId,
            txDate: _date,
            amountPaisa: paisa,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hint = switch (_txType) {
      'capital_deposit' => 'Cash enters selected Company Wallet and increases Owner Account B (+).',
      'reimbursement' => 'Cash exits Company Wallet to pay back Owner out-of-pocket Account Q (−).',
      _ => 'Partner-to-partner transfer: Payer Q increases (+), Receiver Q decreases (−). Zero company cash change.',
    };

    return AlertDialog(
      title: const Text('Owner Capital & Partner Settlement'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBox(message: _error!),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _txType,
                decoration: const InputDecoration(labelText: 'Settlement Type'),
                items: const [
                  DropdownMenuItem(
                    value: 'partner_settlement',
                    child: Text('Partner-to-Partner Settlement (Q_i <-> Q_j)'),
                  ),
                  DropdownMenuItem(
                    value: 'capital_deposit',
                    child: Text('Owner Capital Deposit into Wallet (+B_i)'),
                  ),
                  DropdownMenuItem(
                    value: 'reimbursement',
                    child: Text('Company Reimburses Owner Out-of-Pocket (−Q_i)'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _txType = v);
                },
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: SksColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(color: SksColors.border),
                ),
                child: Text(hint, style: const TextStyle(fontSize: 12)),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _ownerId,
                decoration: InputDecoration(
                  labelText: _txType == 'partner_settlement'
                      ? 'Paying Partner (From Owner) *'
                      : 'Owner *',
                ),
                items: [
                  for (final o in widget.owners)
                    DropdownMenuItem(
                      value: o.ownerId,
                      child: Text(
                        '${o.fullName} (Q: ${o.q.format(showPlusSign: true)})',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _ownerId = v),
              ),
              const SizedBox(height: 10),
              if (_txType == 'partner_settlement')
                DropdownButtonFormField<String>(
                  initialValue: _counterpartyId,
                  decoration: const InputDecoration(
                    labelText: 'Receiving Partner (To Owner) *',
                  ),
                  items: [
                    for (final o in widget.owners)
                      DropdownMenuItem(
                        value: o.ownerId,
                        child: Text(
                          '${o.fullName} (Q: ${o.q.format(showPlusSign: true)})',
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _counterpartyId = v),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _walletId,
                  decoration: const InputDecoration(labelText: 'Company Wallet *'),
                  items: [
                    for (final w in widget.wallets)
                      DropdownMenuItem(
                        value: w.walletId,
                        child: Text('${w.name} (${w.balance.format()})'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _walletId = v),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (৳) *'),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Settlement Date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                  ),
                  child: Text(
                    '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Posting...' : 'Confirm Settlement'),
        ),
      ],
    );
  }
}

Future<bool> showEditEquitySharesDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<OwnerPosition> owners,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _EditEquitySharesDialog(
      ref: ref,
      owners: owners.where((o) => o.status == 'active').toList(),
    ),
  );
  return res ?? false;
}

class _EditEquitySharesDialog extends StatefulWidget {
  const _EditEquitySharesDialog({required this.ref, required this.owners});
  final WidgetRef ref;
  final List<OwnerPosition> owners;

  @override
  State<_EditEquitySharesDialog> createState() =>
      _EditEquitySharesDialogState();
}

class _EditEquitySharesDialogState extends State<_EditEquitySharesDialog> {
  late final List<TextEditingController> _pctCtrls;
  final _notesCtrl = TextEditingController();
  DateTime _effectiveFrom = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pctCtrls = [
      for (final o in widget.owners)
        TextEditingController(text: (o.currentBasisPoints / 100).toStringAsFixed(2)),
    ];
  }

  @override
  void dispose() {
    for (final c in _pctCtrls) {
      c.dispose();
    }
    _notesCtrl.dispose();
    super.dispose();
  }

  int _totalBps() {
    var sum = 0;
    for (final c in _pctCtrls) {
      final parsed = double.tryParse(c.text.trim()) ?? 0;
      sum += (parsed * 100).round();
    }
    return sum;
  }

  Future<void> _submit() async {
    final total = _totalBps();
    if (total != 10000) {
      setState(
        () => _error =
            'Equity basis points must total exactly 100.00% (10,000 bps). Currently ${(total / 100).toStringAsFixed(2)}%.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final shares = <({String ownerId, int basisPoints, int sortOrder})>[];
      for (var i = 0; i < widget.owners.length; i++) {
        final bps = ((double.tryParse(_pctCtrls[i].text.trim()) ?? 0) * 100).round();
        shares.add((
          ownerId: widget.owners[i].ownerId,
          basisPoints: bps,
          sortOrder: i,
        ));
      }
      await widget.ref.read(ledgerRepositoryProvider).saveEquityShareSet(
            effectiveFrom: _effectiveFrom,
            shares: shares,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sumBps = _totalBps();

    return AlertDialog(
      title: const Text('Configure Owner Equity % Split'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Future profit allocations and shared owner investments split strictly by this schedule (Total: ${(sumBps / 100).toStringAsFixed(2)}%).',
                style: TextStyle(
                  fontSize: 12,
                  color: sumBps == 10000 ? SksColors.positive : SksColors.warning,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                _ErrorBox(message: _error!),
                const SizedBox(height: 10),
              ],
              for (var i = 0; i < widget.owners.length; i++) ...[
                TextField(
                  controller: _pctCtrls[i],
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: '${widget.owners[i].fullName} (${widget.owners[i].staffCode}) %',
                  ),
                ),
                const SizedBox(height: 10),
              ],
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _effectiveFrom,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => _effectiveFrom = picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Effective From Date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                  ),
                  child: Text(
                    '${_effectiveFrom.year}-${_effectiveFrom.month.toString().padLeft(2, '0')}-${_effectiveFrom.day.toString().padLeft(2, '0')}',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Resolution / Notes'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Save Equity Schedule'),
        ),
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: SksColors.negativeBg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: SksColors.negative),
      ),
      child: Text(
        message,
        style: const TextStyle(color: SksColors.negative, fontSize: 12),
      ),
    );
  }
}
