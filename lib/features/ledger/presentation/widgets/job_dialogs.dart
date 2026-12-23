import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_models.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/ledger_models.dart';
import '../ledger_providers.dart';

Future<ClientSummary?> showCreateClientDialog(
  BuildContext context,
  WidgetRef ref,
) {
  return showDialog<ClientSummary>(
    context: context,
    builder: (ctx) => _CreateClientDialog(ref: ref),
  );
}

class _CreateClientDialog extends StatefulWidget {
  const _CreateClientDialog({required this.ref});
  final WidgetRef ref;

  @override
  State<_CreateClientDialog> createState() => _CreateClientDialogState();
}

class _CreateClientDialogState extends State<_CreateClientDialog> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _companyCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Client name is required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final created = await widget.ref.read(ledgerRepositoryProvider).saveClient(
            name: name,
            phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            company: _companyCtrl.text.trim().isEmpty ? null : _companyCtrl.text.trim(),
            email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
          );
      widget.ref.invalidate(clientsProvider);
      if (mounted) Navigator.of(context).pop(created);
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
      title: const Text('New Client'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              _InlineErrorBanner(message: _error!),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Client Name *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _companyCtrl,
              decoration: const InputDecoration(labelText: 'Company / Organization'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              decoration: const InputDecoration(labelText: 'Phone Number'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _emailCtrl,
              decoration: const InputDecoration(labelText: 'Email Address'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Save Client'),
        ),
      ],
    );
  }
}

Future<bool> showCreateJobDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _CreateJobDialog(ref: ref),
  );
  return res ?? false;
}

class _CreateJobDialog extends StatefulWidget {
  const _CreateJobDialog({required this.ref});
  final WidgetRef ref;

  @override
  State<_CreateJobDialog> createState() => _CreateJobDialogState();
}

class _CreateJobDialogState extends State<_CreateJobDialog> {
  final _titleCtrl = TextEditingController();
  final _revenueCtrl = TextEditingController();
  final _investCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  List<ClientSummary> _clients = const [];
  List<WalletBalance> _wallets = const [];
  List<ExpenseSector> _sectors = const [];
  String? _selectedClientId;
  String? _walletId;
  String? _sectorId;
  String _workMethod = 'contract';
  DateTime _workDate = DateTime.now();
  DateTime? _dueDate;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLookups();
  }

  Future<void> _loadLookups() async {
    try {
      final repo = widget.ref.read(ledgerRepositoryProvider);
      final results = await Future.wait([
        repo.fetchClients(),
        repo.fetchWallets(),
        repo.fetchSectors(),
      ]);
      if (!mounted) return;
      final clients = results[0] as List<ClientSummary>;
      final wallets =
          (results[1] as List<WalletBalance>).where((w) => w.isActive).toList();
      final sectors = results[2] as List<ExpenseSector>;
      setState(() {
        _clients = clients;
        _wallets = wallets;
        _sectors = sectors;
        _walletId = wallets.isNotEmpty ? wallets.first.walletId : null;
        _sectorId = sectors.isNotEmpty ? sectors.first.id : null;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _revenueCtrl.dispose();
    _investCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Job title is required.');
      return;
    }
    int revenuePaisa;
    try {
      revenuePaisa = Money.parse(_revenueCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid agreed revenue amount.');
      return;
    }
    if (revenuePaisa < 0) {
      setState(() => _error = 'Agreed revenue cannot be negative.');
      return;
    }

    int investPaisa = 0;
    if (_investCtrl.text.trim().isNotEmpty) {
      try {
        investPaisa = Money.parse(_investCtrl.text).paisa;
      } catch (_) {
        setState(() => _error = 'Enter a valid initial invest amount.');
        return;
      }
      if (investPaisa < 0) {
        setState(() => _error = 'Initial invest cannot be negative.');
        return;
      }
      if (investPaisa > 0 && (_walletId == null || _sectorId == null)) {
        setState(() => _error = 'Select source wallet and sector for initial invest.');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = widget.ref.read(ledgerRepositoryProvider);
      final createdJob = await repo.saveJob(
        title: title,
        clientId: _selectedClientId,
        workDate: _workDate,
        dueDate: _dueDate,
        workMethod: _workMethod,
        agreedRevenuePaisa: revenuePaisa,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );
      if (investPaisa > 0) {
        final jobId = createdJob['id'] as String;
        await repo.saveExpense(
          title: 'Initial Invest • $title',
          jobId: jobId,
          sectorId: _sectorId!,
          expenseDate: _workDate,
          treatment: 'operating',
          amountPaisa: investPaisa,
          funders: [
            ExpenseFunderInput.wallet(
              walletId: _walletId!,
              amountPaisa: investPaisa,
            ),
          ],
          notes: 'Recorded from New Work Bite auto-calculator',
        );
      }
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
    final budgetPaisa = _tryParseMoney(_revenueCtrl.text).paisa;
    final investPaisa = _tryParseMoney(_investCtrl.text).paisa;
    final autoProfitPaisa = budgetPaisa - investPaisa;
    final marginPct = budgetPaisa > 0
        ? (autoProfitPaisa * 100 / budgetPaisa).toStringAsFixed(1)
        : '0.0';

    return AlertDialog(
      title: const Text('New Work Bite / Job'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _InlineErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Job Title / Scope *',
                  hintText: 'e.g., Gulshan Tower Electrical Retrofit',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _selectedClientId,
                      decoration: const InputDecoration(labelText: 'Client (Optional)'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Direct / Unspecified Client'),
                        ),
                        for (final c in _clients)
                          DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text(
                              c.company == null || c.company!.isEmpty
                                  ? c.name
                                  : '${c.name} (${c.company})',
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedClientId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final added = await showCreateClientDialog(context, widget.ref);
                      if (added != null && mounted) {
                        setState(() {
                          _clients = [..._clients, added];
                          _selectedClientId = added.id;
                        });
                      }
                    },
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const Text('Client'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _workMethod,
                      decoration: const InputDecoration(labelText: 'Work Method'),
                      items: const [
                        DropdownMenuItem(value: 'contract', child: Text('Contract')),
                        DropdownMenuItem(value: 'hourly', child: Text('Hourly')),
                        DropdownMenuItem(value: 'piecework', child: Text('Piecework')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _workMethod = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _revenueCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Agreed Revenue (৳) *',
                        hintText: '10000.00',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _investCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Initial Invest (৳, Optional)',
                        hintText: '0.00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _walletId,
                      decoration: const InputDecoration(labelText: 'Invest Wallet'),
                      items: [
                        for (final w in _wallets)
                          DropdownMenuItem(
                            value: w.walletId,
                            child: Text(w.name, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) => setState(() => _walletId = v),
                    ),
                  ),
                ],
              ),
              if (investPaisa > 0 && _sectors.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _sectorId,
                  decoration: const InputDecoration(labelText: 'Invest Expense Sector'),
                  items: [
                    for (final s in _sectors)
                      DropdownMenuItem(
                        value: s.id,
                        child: Text('${s.nameEn} (${s.nameBn})'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _sectorId = v),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: autoProfitPaisa >= 0
                      ? SksColors.positiveBg
                      : SksColors.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(
                    color: autoProfitPaisa >= 0
                        ? SksColors.positive.withValues(alpha: 0.4)
                        : SksColors.negative.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  children: [
                    _KeyValueRow(
                      label: 'Agreed Budget (R)',
                      value: Money(budgetPaisa).format(),
                    ),
                    _KeyValueRow(
                      label: 'Initial Invest (E)',
                      value: Money(investPaisa).format(),
                    ),
                    const Divider(height: 10),
                    _KeyValueRow(
                      label: 'Auto Profit (P = R − E • $marginPct%)',
                      value: Money(autoProfitPaisa).format(showPlusSign: true),
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _DatePickerTile(
                      label: 'Work Date',
                      value: _workDate,
                      onPick: (picked) => setState(() => _workDate = picked),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _DatePickerTile(
                      label: 'Due Date (Aging)',
                      value: _dueDate,
                      nullable: true,
                      onPick: (picked) => setState(() => _dueDate = picked),
                      onClear: () => setState(() => _dueDate = null),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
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
          child: Text(_saving ? 'Creating...' : 'Create Job'),
        ),
      ],
    );
  }
}

Future<bool> showRecordCollectionDialog(
  BuildContext context,
  WidgetRef ref, {
  required JobProfitSummary job,
  required List<WalletBalance> wallets,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _RecordCollectionDialog(
      ref: ref,
      job: job,
      wallets: wallets.where((w) => w.isActive).toList(),
    ),
  );
  return res ?? false;
}

class _RecordCollectionDialog extends StatefulWidget {
  const _RecordCollectionDialog({
    required this.ref,
    required this.job,
    required this.wallets,
  });

  final WidgetRef ref;
  final JobProfitSummary job;
  final List<WalletBalance> wallets;

  @override
  State<_RecordCollectionDialog> createState() => _RecordCollectionDialogState();
}

class _RecordCollectionDialogState extends State<_RecordCollectionDialog> {
  late final TextEditingController _amountCtrl;
  final _refNoCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _walletId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.job.duePaisa > 0
          ? (widget.job.duePaisa / 100).toStringAsFixed(2)
          : '',
    );
    _walletId = widget.wallets.isNotEmpty ? widget.wallets.first.walletId : null;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refNoCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_walletId == null) {
      setState(() => _error = 'No accessible wallet available.');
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
      setState(() => _error = 'Collection amount must be positive.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(ledgerRepositoryProvider).recordCollection(
            jobId: widget.job.jobId,
            walletId: _walletId!,
            amountPaisa: paisa,
            collectionDate: _date,
            referenceNo: _refNoCtrl.text.trim().isEmpty ? null : _refNoCtrl.text.trim(),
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
    final entered = _tryParseMoney(_amountCtrl.text);
    final overpayment = entered.paisa > widget.job.duePaisa
        ? entered.paisa - widget.job.duePaisa
        : 0;

    return AlertDialog(
      title: Text('Record Collection • ${widget.job.jobCode}'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.job.title} • Remaining Due: ${widget.job.due.format()}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                _InlineErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              DropdownButtonFormField<String>(
                initialValue: _walletId,
                decoration: const InputDecoration(labelText: 'Deposit Into Wallet *'),
                items: [
                  for (final w in widget.wallets)
                    DropdownMenuItem(
                      value: w.walletId,
                      child: Text('${w.name} (${w.balance.format()})'),
                    ),
                ],
                onChanged: (v) => setState(() => _walletId = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Collection Amount (৳) *'),
              ),
              if (overpayment > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: SksColors.warningBg,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: SksColors.warning),
                  ),
                  child: Text(
                    'Overpayment of ${Money(overpayment).format()} will be recorded as Client Credit (৳${(overpayment / 100).toStringAsFixed(2)}).',
                    style: const TextStyle(color: SksColors.warning, fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _DatePickerTile(
                label: 'Collection Date',
                value: _date,
                onPick: (picked) => setState(() => _date = picked),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _refNoCtrl,
                decoration: const InputDecoration(labelText: 'Reference / Cheque / TrxID'),
              ),
              const SizedBox(height: 12),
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
          child: Text(_saving ? 'Recording...' : 'Record Collection'),
        ),
      ],
    );
  }
}

Future<bool> showAddJobBillDialog(
  BuildContext context,
  WidgetRef ref, {
  required JobProfitSummary job,
  required List<UserProfile> people,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _AddJobBillDialog(ref: ref, job: job, people: people),
  );
  return res ?? false;
}

class _AddJobBillDialog extends StatefulWidget {
  const _AddJobBillDialog({
    required this.ref,
    required this.job,
    required this.people,
  });

  final WidgetRef ref;
  final JobProfitSummary job;
  final List<UserProfile> people;

  @override
  State<_AddJobBillDialog> createState() => _AddJobBillDialogState();
}

class _AddJobBillDialogState extends State<_AddJobBillDialog> {
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _personId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final eligible = widget.people
        .where((p) => p.role != AppRole.superAdmin && p.status == 'active')
        .toList();
    if (eligible.isNotEmpty) _personId = eligible.first.id;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_personId == null) {
      setState(() => _error = 'Select a team member.');
      return;
    }
    if (_descCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Work/bill description is required.');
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
      setState(() => _error = 'Bill amount must be positive.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(ledgerRepositoryProvider).addJobBill(
            jobId: widget.job.jobId,
            personId: _personId!,
            description: _descCtrl.text.trim(),
            amountPaisa: paisa,
            billDate: _date,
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
    final eligible = widget.people
        .where((p) => p.role != AppRole.superAdmin && p.status == 'active')
        .toList();

    return AlertDialog(
      title: Text('Add Team Job Bill • ${widget.job.jobCode}'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _InlineErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              DropdownButtonFormField<String>(
                initialValue: _personId,
                decoration: const InputDecoration(labelText: 'Person (Payable Party) *'),
                items: [
                  for (final p in eligible)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text('${p.fullName} (${p.staffCode} • ${p.role.dbValue})'),
                    ),
                ],
                onChanged: (v) => setState(() => _personId = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descCtrl,
                decoration: const InputDecoration(labelText: 'Work Description *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Bill Amount (৳) *'),
              ),
              const SizedBox(height: 12),
              _DatePickerTile(
                label: 'Bill Date',
                value: _date,
                onPick: (picked) => setState(() => _date = picked),
              ),
              const SizedBox(height: 12),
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
          child: Text(_saving ? 'Saving...' : 'Add Job Bill'),
        ),
      ],
    );
  }
}

Future<bool> showAllocateProfitDialog(
  BuildContext context,
  WidgetRef ref, {
  required JobProfitSummary job,
  required CompanyPnlSummary companyPnl,
  required List<OwnerPosition> ownerPositions,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _AllocateProfitDialog(
      ref: ref,
      job: job,
      companyPnl: companyPnl,
      ownerPositions: ownerPositions,
    ),
  );
  return res ?? false;
}

class _AllocateProfitDialog extends StatefulWidget {
  const _AllocateProfitDialog({
    required this.ref,
    required this.job,
    required this.companyPnl,
    required this.ownerPositions,
  });

  final WidgetRef ref;
  final JobProfitSummary job;
  final CompanyPnlSummary companyPnl;
  final List<OwnerPosition> ownerPositions;

  @override
  State<_AllocateProfitDialog> createState() => _AllocateProfitDialogState();
}

class _AllocateProfitDialogState extends State<_AllocateProfitDialog> {
  late final TextEditingController _amountCtrl;
  final _notesCtrl = TextEditingController();
  String _targetType = 'owner_ledger';
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  int get _maxAllocatable => math.max(
        0,
        math.min(
          widget.job.allocatableNowPaisa,
          widget.companyPnl.companyFreeCashPaisa,
        ),
      );

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: _maxAllocatable > 0 ? (_maxAllocatable / 100).toStringAsFixed(2) : '',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    int paisa;
    try {
      paisa = Money.parse(_amountCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid allocation amount.');
      return;
    }
    if (paisa <= 0) {
      setState(() => _error = 'Allocation amount must be positive.');
      return;
    }
    if (paisa > widget.job.allocatableNowPaisa) {
      setState(() => _error = 'Exceeds job allocatable realized profit.');
      return;
    }
    if (_targetType == 'owner_ledger' &&
        paisa > widget.companyPnl.companyFreeCashPaisa) {
      setState(() => _error = 'Exceeds Company Free Cash cap.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(ledgerRepositoryProvider).allocateProfit(
            jobId: widget.job.jobId,
            allocationDate: _date,
            targetType: _targetType,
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
    final activeOwners = widget.ownerPositions
        .where((o) => o.status == 'active' && o.currentBasisPoints > 0)
        .toList();
    final sumBps = activeOwners.fold<int>(0, (s, o) => s + o.currentBasisPoints);
    final enteredMoney = _tryParseMoney(_amountCtrl.text);
    final splits = sumBps == 10000 && enteredMoney.paisa > 0
        ? Money.splitLargestRemainder(
            enteredMoney,
            activeOwners.map((o) => o.currentBasisPoints).toList(),
          )
        : const <Money>[];

    return AlertDialog(
      title: Text('Allocate Realized Profit • ${widget.job.jobCode}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: SksColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                  border: Border.all(color: SksColors.border),
                ),
                child: Column(
                  children: [
                    _KeyValueRow(
                      label: 'Realized Profit Formula',
                      value: 'min(Collected, Revenue) − Costs − Allocated',
                    ),
                    const SizedBox(height: 4),
                    _KeyValueRow(
                      label: 'Job Allocatable Now',
                      value: widget.job.allocatableNow.format(),
                      bold: true,
                    ),
                    const SizedBox(height: 4),
                    _KeyValueRow(
                      label: 'Company Free Cash Cap',
                      value: Money(widget.companyPnl.companyFreeCashPaisa).format(),
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                _InlineErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'owner_ledger',
                    label: Text('Credit Owners by Equity %'),
                  ),
                  ButtonSegment(
                    value: 'business_reserve',
                    label: Text('Business Reserve'),
                  ),
                ],
                selected: {_targetType},
                onSelectionChanged: (s) => setState(() => _targetType = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Allocation Amount (৳) *'),
              ),
              if (_targetType == 'owner_ledger' && splits.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: SksColors.positiveBg,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: SksColors.positive.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LIVE EQUITY CREDIT PREVIEW (ACCOUNT B)',
                        style: TextStyle(
                          color: SksColors.positive,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (var i = 0; i < activeOwners.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: _KeyValueRow(
                            label:
                                '${activeOwners[i].fullName} (${activeOwners[i].equityPercent.toStringAsFixed(2)}%)',
                            value: splits[i].format(showPlusSign: true),
                            bold: true,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _DatePickerTile(
                label: 'Allocation Date',
                value: _date,
                onPick: (picked) => setState(() => _date = picked),
              ),
              const SizedBox(height: 12),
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
          child: Text(_saving ? 'Allocating...' : 'Confirm Allocation'),
        ),
      ],
    );
  }
}

class _DatePickerTile extends StatelessWidget {
  const _DatePickerTile({
    required this.label,
    required this.value,
    required this.onPick,
    this.nullable = false,
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPick;
  final bool nullable;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final formatted = value == null
        ? 'Not set'
        : '${value!.year.toString().padLeft(4, '0')}-${value!.month.toString().padLeft(2, '0')}-${value!.day.toString().padLeft(2, '0')}';

    return InkWell(
      onTap: () async {
        final initial = value ?? DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: DateTime(2020),
          lastDate: DateTime(2035),
        );
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: nullable && value != null && onClear != null
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 16),
                  onPressed: onClear,
                )
              : const Icon(Icons.calendar_today_outlined, size: 16),
        ),
        child: Text(formatted),
      ),
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  const _InlineErrorBanner({required this.message});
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

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

Money _tryParseMoney(String text) {
  try {
    return Money.parse(text);
  } catch (_) {
    return Money.zero;
  }
}
