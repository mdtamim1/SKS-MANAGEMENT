import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';

Money tryParseMoney(String text) {
  try {
    return Money.parse(text);
  } catch (_) {
    return Money.zero;
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);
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

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.label,
    required this.value,
    required this.onPick,
  });

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final text =
        '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2020),
          lastDate: DateTime(2035),
        );
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16),
        ),
        child: Text(text),
      ),
    );
  }
}

class _PaymentSourceSelector extends StatelessWidget {
  const _PaymentSourceSelector({
    required this.source,
    required this.owners,
    required this.selectedOwnerId,
    required this.onSourceChanged,
    required this.onOwnerChanged,
  });

  final String source; // 'company_box' | 'owner'
  final List<OwnerLedgerSummary> owners;
  final String? selectedOwnerId;
  final ValueChanged<String> onSourceChanged;
  final ValueChanged<String?> onOwnerChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: source,
          decoration: const InputDecoration(
            labelText: 'Pay From',
          ),
          items: [
            const DropdownMenuItem(
              value: 'company_box',
              child: Text('Company Cash Box'),
            ),
            if (owners.isNotEmpty)
              const DropdownMenuItem(
                value: 'owner',
                child: Text('Owner Balance'),
              ),
          ],
          onChanged: (v) {
            if (v != null) onSourceChanged(v);
          },
        ),
        if (source == 'owner' && owners.isNotEmpty) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: selectedOwnerId ?? owners.first.id,
            decoration: const InputDecoration(labelText: 'Select Owner *'),
            items: [
              for (final o in owners)
                DropdownMenuItem(
                  value: o.id,
                  child: Text('${o.name} (${o.currentBalance.format()})'),
                ),
            ],
            onChanged: onOwnerChanged,
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Add Owner & Owner Ledger Transaction
// ---------------------------------------------------------------------------
Future<bool> showAddOwnerDialog(BuildContext context, WidgetRef ref) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _AddOwnerDialog(ref: ref),
  );
  return res ?? false;
}

class _AddOwnerDialog extends StatefulWidget {
  const _AddOwnerDialog({required this.ref});
  final WidgetRef ref;

  @override
  State<_AddOwnerDialog> createState() => _AddOwnerDialogState();
}

class _AddOwnerDialogState extends State<_AddOwnerDialog> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _openingCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _openingIsPayable = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _openingCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Owner name is required.');
      return;
    }
    var opening = 0;
    if (_openingCtrl.text.trim().isNotEmpty) {
      try {
        opening = Money.parse(_openingCtrl.text).paisa.abs();
      } catch (_) {
        setState(() => _error = 'Enter a valid previous balance amount.');
        return;
      }
      if (_openingIsPayable) opening = -opening;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).createOwner(
            name: name,
            phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            openingBalancePaisa: opening,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Owner'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[_ErrorBanner(_error!), const SizedBox(height: 10)],
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Owner Name *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone (Optional)'),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Previous Receivable +')),
                  ButtonSegment(value: true, label: Text('Previous Payable −')),
                ],
                selected: {_openingIsPayable},
                onSelectionChanged: (s) =>
                    setState(() => _openingIsPayable = s.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _openingCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Opening Previous Balance (৳, Optional)',
                  hintText: '0.00',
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
          child: Text(_saving ? 'Saving...' : 'Add Owner'),
        ),
      ],
    );
  }
}

Future<bool> showOwnerTxnDialog(
  BuildContext context,
  WidgetRef ref, {
  required OwnerLedgerSummary owner,
  required String initialType, // 'deposit' | 'withdraw' | 'previous_receivable' | 'previous_payable'
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _OwnerTxnDialog(
      ref: ref,
      owner: owner,
      initialType: initialType,
    ),
  );
  return res ?? false;
}

class _OwnerTxnDialog extends StatefulWidget {
  const _OwnerTxnDialog({
    required this.ref,
    required this.owner,
    required this.initialType,
  });

  final WidgetRef ref;
  final OwnerLedgerSummary owner;
  final String initialType;

  @override
  State<_OwnerTxnDialog> createState() => _OwnerTxnDialogState();
}

class _OwnerTxnDialogState extends State<_OwnerTxnDialog> {
  final _amountCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  late String _txType;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _txType = widget.initialType;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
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
    setState(() { _saving = true; _error = null; });
    try {
      await widget.ref.read(unifiedRepositoryProvider).addOwnerTxn(
            ownerId: widget.owner.id,
            txType: _txType,
            amountPaisa: paisa,
            txDate: _date,
            title: _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.owner.name} • Ledger Entry'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[_ErrorBanner(_error!), const SizedBox(height: 10)],
              DropdownButtonFormField<String>(
                initialValue: _txType,
                decoration: const InputDecoration(labelText: 'Entry Type *'),
                items: const [
                  DropdownMenuItem(
                    value: 'deposit',
                    child: Text('Deposit Money'),
                  ),
                  DropdownMenuItem(
                    value: 'withdraw',
                    child: Text('Withdraw Money'),
                  ),
                  DropdownMenuItem(
                    value: 'previous_receivable',
                    child: Text('Previous Receivable +'),
                  ),
                  DropdownMenuItem(
                    value: 'previous_payable',
                    child: Text('Previous Payable −'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _txType = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (৳) *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description / Reason (Optional)',
                ),
              ),
              const SizedBox(height: 10),
              _DateTile(
                label: 'Date',
                value: _date,
                onPick: (d) => setState(() => _date = d),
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
          child: Text(_saving ? 'Saving...' : 'Save Entry'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Add Staff / Manager & Staff Ledger Transactions (Pay, Prev Due, Rate)
// ---------------------------------------------------------------------------
Future<bool> showAddStaffDialog(
  BuildContext context,
  WidgetRef ref, {
  required String roleType, // 'manager' | 'staff'
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _AddStaffDialog(ref: ref, roleType: roleType),
  );
  return res ?? false;
}

class _AddStaffDialog extends StatefulWidget {
  const _AddStaffDialog({required this.ref, required this.roleType});
  final WidgetRef ref;
  final String roleType;

  @override
  State<_AddStaffDialog> createState() => _AddStaffDialogState();
}

class _AddStaffDialogState extends State<_AddStaffDialog> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _desigCtrl = TextEditingController();
  final _salaryCtrl = TextEditingController();
  final _openingCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _openingIsAdvance = false;
  DateTime _joinDate = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _desigCtrl.dispose();
    _salaryCtrl.dispose();
    _openingCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Full name is required.');
      return;
    }
    var salaryPaisa = 0;
    if (_salaryCtrl.text.trim().isNotEmpty) {
      try {
        salaryPaisa = Money.parse(_salaryCtrl.text).paisa;
      } catch (_) {
        setState(() => _error = 'Enter a valid monthly salary rate.');
        return;
      }
    }
    if (salaryPaisa < 0) {
      setState(() => _error = 'Salary cannot be negative.');
      return;
    }
    var openingPaisa = 0;
    if (_openingCtrl.text.trim().isNotEmpty) {
      try {
        openingPaisa = Money.parse(_openingCtrl.text).paisa.abs();
      } catch (_) {
        setState(() => _error = 'Enter a valid previous due amount.');
        return;
      }
      if (_openingIsAdvance) openingPaisa = -openingPaisa;
    }

    setState(() { _saving = true; _error = null; });
    try {
      await widget.ref.read(unifiedRepositoryProvider).createStaff(
            roleType: widget.roleType,
            fullName: name,
            phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            designation:
                _desigCtrl.text.trim().isEmpty ? null : _desigCtrl.text.trim(),
            monthlySalaryPaisa: salaryPaisa,
            joinDate: _joinDate,
            openingDuePaisa: openingPaisa,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleLabel = widget.roleType == 'manager' ? 'Manager' : 'Staff';
    return AlertDialog(
      title: Text('Add $roleLabel'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[_ErrorBanner(_error!), const SizedBox(height: 10)],
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(labelText: '$roleLabel Name *'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Phone'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _desigCtrl,
                      decoration: const InputDecoration(labelText: 'Designation'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _salaryCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Monthly Salary Rate (৳ • Auto added 1st of month)',
                  hintText: '10000.00',
                ),
              ),
              const SizedBox(height: 10),
              _DateTile(
                label: 'Join Date',
                value: _joinDate,
                onPick: (d) => setState(() => _joinDate = d),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Previous Due +')),
                  ButtonSegment(value: true, label: Text('Previous Advance −')),
                ],
                selected: {_openingIsAdvance},
                onSelectionChanged: (s) =>
                    setState(() => _openingIsAdvance = s.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _openingCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Previous Balance (৳, Optional)',
                  hintText: '0.00',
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
          child: Text(_saving ? 'Adding...' : 'Add $roleLabel'),
        ),
      ],
    );
  }
}

Future<bool> showEditStaffRateDialog(
  BuildContext context,
  WidgetRef ref, {
  required StaffLedgerSummary person,
}) async {
  final ctrl = TextEditingController(
    text: (person.monthlySalaryPaisa / 100).toStringAsFixed(2),
  );
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Monthly Salary • ${person.fullName}'),
      content: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Monthly Salary Rate (৳) *'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            final paisa = tryParseMoney(ctrl.text).paisa;
            await ref.read(unifiedRepositoryProvider).updateStaffRate(
                  personId: person.id,
                  monthlySalaryPaisa: paisa,
                );
            invalidateAllUnifiedProviders(ref.invalidate);
            if (ctx.mounted) Navigator.of(ctx).pop(true);
          },
          child: const Text('Update Rate'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  return ok ?? false;
}

Future<bool> showStaffTxnDialog(
  BuildContext context,
  WidgetRef ref, {
  required StaffLedgerSummary person,
  required List<OwnerLedgerSummary> owners,
  required String initialType, // 'salary_payment' | 'previous_due' | 'advance_taken'
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _StaffTxnDialog(
      ref: ref,
      person: person,
      owners: owners,
      initialType: initialType,
    ),
  );
  return res ?? false;
}

class _StaffTxnDialog extends StatefulWidget {
  const _StaffTxnDialog({
    required this.ref,
    required this.person,
    required this.owners,
    required this.initialType,
  });

  final WidgetRef ref;
  final StaffLedgerSummary person;
  final List<OwnerLedgerSummary> owners;
  final String initialType;

  @override
  State<_StaffTxnDialog> createState() => _StaffTxnDialogState();
}

class _StaffTxnDialogState extends State<_StaffTxnDialog> {
  late final TextEditingController _amountCtrl;
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  late String _txType;
  String _source = 'company_box';
  String? _ownerId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _txType = widget.initialType;
    _ownerId = widget.owners.isNotEmpty ? widget.owners.first.id : null;
    final defaultAmt =
        (_txType == 'salary_payment' && widget.person.pendingBalancePaisa > 0)
            ? (widget.person.pendingBalancePaisa / 100).toStringAsFixed(2)
            : '';
    _amountCtrl = TextEditingController(text: defaultAmt);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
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
    final useSource = _txType == 'previous_due' ? 'ledger_only' : _source;
    if (useSource == 'owner' && _ownerId == null) {
      setState(() => _error = 'Select an Owner first.');
      return;
    }

    setState(() { _saving = true; _error = null; });
    try {
      await widget.ref.read(unifiedRepositoryProvider).addStaffTxn(
            personId: widget.person.id,
            txType: _txType,
            amountPaisa: paisa,
            txDate: _date,
            paymentSource: useSource,
            ownerId: useSource == 'owner' ? _ownerId : null,
            title: _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.person.fullName} • Entry'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[_ErrorBanner(_error!), const SizedBox(height: 10)],
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: SksColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(color: SksColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Current Pending Balance:', style: TextStyle(fontSize: 12)),
                    Text(
                      widget.person.pendingBalance.format(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _txType,
                decoration: const InputDecoration(labelText: 'Action Type *'),
                items: const [
                  DropdownMenuItem(
                    value: 'salary_payment',
                    child: Text('Pay Salary / Clear Balance'),
                  ),
                  DropdownMenuItem(
                    value: 'previous_due',
                    child: Text('Add Previous Due +'),
                  ),
                  DropdownMenuItem(
                    value: 'advance_taken',
                    child: Text('Give Advance −'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _txType = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (৳) *'),
              ),
              if (_txType != 'previous_due') ...[
                const SizedBox(height: 10),
                _PaymentSourceSelector(
                  source: _source,
                  owners: widget.owners,
                  selectedOwnerId: _ownerId,
                  onSourceChanged: (s) => setState(() => _source = s),
                  onOwnerChanged: (id) => setState(() => _ownerId = id),
                ),
              ],
              const SizedBox(height: 10),
              _DateTile(
                label: 'Date',
                value: _date,
                onPick: (d) => setState(() => _date = d),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Description (Optional)'),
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
          child: Text(_saving ? 'Saving...' : 'Confirm'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Create Work & Work Transactions
// ---------------------------------------------------------------------------
Future<bool> showCreateWorkDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<OwnerLedgerSummary> owners,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _CreateWorkDialog(ref: ref, owners: owners),
  );
  return res ?? false;
}

class _CreateWorkDialog extends StatefulWidget {
  const _CreateWorkDialog({required this.ref, required this.owners});
  final WidgetRef ref;
  final List<OwnerLedgerSummary> owners;

  @override
  State<_CreateWorkDialog> createState() => _CreateWorkDialogState();
}

class _CreateWorkDialogState extends State<_CreateWorkDialog> {
  final _titleCtrl = TextEditingController();
  final _clientCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _contractCtrl = TextEditingController();
  final _advanceCtrl = TextEditingController();
  final _expenseCtrl = TextEditingController();
  final _prevDueCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _expSource = 'company_box';
  String? _ownerId;
  DateTime _workDate = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ownerId = widget.owners.isNotEmpty ? widget.owners.first.id : null;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _clientCtrl.dispose();
    _phoneCtrl.dispose();
    _contractCtrl.dispose();
    _advanceCtrl.dispose();
    _expenseCtrl.dispose();
    _prevDueCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Work title is required.');
      return;
    }
    final contractPaisa = tryParseMoney(_contractCtrl.text).paisa;
    final advancePaisa = tryParseMoney(_advanceCtrl.text).paisa;
    final expPaisa = tryParseMoney(_expenseCtrl.text).paisa;
    final prevDuePaisa = tryParseMoney(_prevDueCtrl.text).paisa;
    if (contractPaisa < 0 ||
        advancePaisa < 0 ||
        expPaisa < 0 ||
        prevDuePaisa < 0) {
      setState(() => _error = 'Amounts cannot be negative.');
      return;
    }
    if (expPaisa > 0 && _expSource == 'owner' && _ownerId == null) {
      setState(() => _error = 'Select an Owner for initial expense.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await widget.ref.read(unifiedRepositoryProvider).createWork(
            title: title,
            clientName:
                _clientCtrl.text.trim().isEmpty ? null : _clientCtrl.text.trim(),
            clientPhone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            contractAmountPaisa: contractPaisa,
            openingDuePaisa: prevDuePaisa,
            workDate: _workDate,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            initialExpensePaisa: expPaisa,
            initialExpenseSource: _expSource,
            initialOwnerId: _expSource == 'owner' ? _ownerId : null,
            clientAdvancePaisa: advancePaisa,
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final contract = tryParseMoney(_contractCtrl.text).paisa;
    final advance = tryParseMoney(_advanceCtrl.text).paisa;
    final exp = tryParseMoney(_expenseCtrl.text).paisa;
    final prevDue = tryParseMoney(_prevDueCtrl.text).paisa;
    final profit = contract - exp;
    final remainingDue = contract + prevDue - advance;

    return AlertDialog(
      title: const Text('New Work'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[_ErrorBanner(_error!), const SizedBox(height: 10)],
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Work Title *',
                  hintText: 'e.g., Office Interior Setup',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _clientCtrl,
                      decoration: const InputDecoration(labelText: 'Client / Party'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Phone'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _contractCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Contract Amount (৳) *',
                        hintText: '20000.00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _advanceCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Client Advance (৳, Optional)',
                        hintText: '0.00',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _expenseCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Initial Expense (৳, Optional)',
                  hintText: '0.00',
                ),
              ),
              if (exp > 0) ...[
                const SizedBox(height: 10),
                _PaymentSourceSelector(
                  source: _expSource,
                  owners: widget.owners,
                  selectedOwnerId: _ownerId,
                  onSourceChanged: (s) => setState(() => _expSource = s),
                  onOwnerChanged: (id) => setState(() => _ownerId = id),
                ),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: profit >= 0 ? SksColors.positiveBg : SksColors.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(
                    color: profit >= 0
                        ? SksColors.positive.withValues(alpha: 0.4)
                        : SksColors.negative.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Auto Net Profit (Contract − Expense)',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          Money(profit).format(showPlusSign: true),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: profit >= 0 ? SksColors.positive : SksColors.negative,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Remaining Client Due',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        Text(
                          Money(remainingDue).format(),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _prevDueCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Previous Client Due (Optional)',
                        hintText: '0.00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DateTile(
                      label: 'Work Date',
                      value: _workDate,
                      onPick: (d) => setState(() => _workDate = d),
                    ),
                  ),
                ],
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
          child: Text(_saving ? 'Creating...' : 'Create Work'),
        ),
      ],
    );
  }
}

Future<bool> showWorkTxnDialog(
  BuildContext context,
  WidgetRef ref, {
  required WorkLedgerSummary work,
  required List<OwnerLedgerSummary> owners,
  required String initialType, // 'work_expense' | 'client_payment' | 'previous_client_due'
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _WorkTxnDialog(
      ref: ref,
      work: work,
      owners: owners,
      initialType: initialType,
    ),
  );
  return res ?? false;
}

class _WorkTxnDialog extends StatefulWidget {
  const _WorkTxnDialog({
    required this.ref,
    required this.work,
    required this.owners,
    required this.initialType,
  });

  final WidgetRef ref;
  final WorkLedgerSummary work;
  final List<OwnerLedgerSummary> owners;
  final String initialType;

  @override
  State<_WorkTxnDialog> createState() => _WorkTxnDialogState();
}

class _WorkTxnDialogState extends State<_WorkTxnDialog> {
  final _titleCtrl = TextEditingController();
  final _catCtrl = TextEditingController();
  late final TextEditingController _amountCtrl;
  final _notesCtrl = TextEditingController();
  late String _txType;
  String _source = 'company_box';
  String? _ownerId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _txType = widget.initialType;
    _ownerId = widget.owners.isNotEmpty ? widget.owners.first.id : null;
    _amountCtrl = TextEditingController(
      text: _txType == 'client_payment' && widget.work.clientDuePaisa > 0
          ? (widget.work.clientDuePaisa / 100).toStringAsFixed(2)
          : '',
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _catCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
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
    final useSource = _txType == 'client_payment'
        ? 'company_box'
        : _txType == 'previous_client_due'
            ? 'ledger_only'
            : _source;
    if (useSource == 'owner' && _ownerId == null) {
      setState(() => _error = 'Select an Owner.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await widget.ref.read(unifiedRepositoryProvider).addWorkTxn(
            workId: widget.work.id,
            txType: _txType,
            amountPaisa: paisa,
            txDate: _date,
            category:
                _catCtrl.text.trim().isEmpty ? null : _catCtrl.text.trim(),
            title:
                _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
            paymentSource: useSource,
            ownerId: useSource == 'owner' ? _ownerId : null,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.work.workCode} • ${widget.work.title}'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[_ErrorBanner(_error!), const SizedBox(height: 10)],
              DropdownButtonFormField<String>(
                initialValue: _txType,
                decoration: const InputDecoration(labelText: 'Entry Type *'),
                items: const [
                  DropdownMenuItem(
                    value: 'work_expense',
                    child: Text('Work Cost / Expense'),
                  ),
                  DropdownMenuItem(
                    value: 'client_payment',
                    child: Text('Client Payment Collected'),
                  ),
                  DropdownMenuItem(
                    value: 'previous_client_due',
                    child: Text('Previous Client Due +'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _txType = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: _txType == 'work_expense'
                      ? 'Where / What Spent On (e.g., Wire / Mistri) *'
                      : 'Description (Optional)',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount (৳) *'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DateTile(
                      label: 'Date',
                      value: _date,
                      onPick: (d) => setState(() => _date = d),
                    ),
                  ),
                ],
              ),
              if (_txType == 'work_expense') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _catCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Category (Material, Labor, Transport...)',
                  ),
                ),
                const SizedBox(height: 10),
                _PaymentSourceSelector(
                  source: _source,
                  owners: widget.owners,
                  selectedOwnerId: _ownerId,
                  onSourceChanged: (s) => setState(() => _source = s),
                  onOwnerChanged: (id) => setState(() => _ownerId = id),
                ),
              ],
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
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Add Bill or Company Expense (2 Distinct Sectors)
// ---------------------------------------------------------------------------
Future<bool> showAddBillExpenseDialog(
  BuildContext context,
  WidgetRef ref, {
  required String initialSector, // 'bill' | 'expense'
  required List<OwnerLedgerSummary> owners,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _AddBillExpenseDialog(
      ref: ref,
      initialSector: initialSector,
      owners: owners,
    ),
  );
  return res ?? false;
}

class _AddBillExpenseDialog extends StatefulWidget {
  const _AddBillExpenseDialog({
    required this.ref,
    required this.initialSector,
    required this.owners,
  });

  final WidgetRef ref;
  final String initialSector;
  final List<OwnerLedgerSummary> owners;

  @override
  State<_AddBillExpenseDialog> createState() => _AddBillExpenseDialogState();
}

class _AddBillExpenseDialogState extends State<_AddBillExpenseDialog> {
  static const _billCats = [
    'Electricity / Current Bill',
    'House / Office Rent',
    'Internet / WiFi Bill',
    'Water / Gas Bill',
    'Service / Maintenance Bill',
    'Other Monthly Bill',
  ];
  static const _expCats = [
    'Office Table / Furniture',
    'Monitor / Computer / Electronics',
    'Tools & Equipment',
    'Transport & Delivery',
    'Stationery & Supplies',
    'Other Company Purchase',
  ];

  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  late String _sector;
  late String _category;
  bool _isPaid = true;
  String _source = 'company_box';
  String? _ownerId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sector = widget.initialSector;
    _category = _sector == 'bill' ? _billCats.first : _expCats.first;
    _ownerId = widget.owners.isNotEmpty ? widget.owners.first.id : null;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Title / description is required.');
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
    if (_isPaid && _source == 'owner' && _ownerId == null) {
      setState(() => _error = 'Select an Owner.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await widget.ref.read(unifiedRepositoryProvider).addBillExpense(
            sector: _sector,
            category: _category,
            title: title,
            amountPaisa: paisa,
            txDate: _date,
            isPaid: _isPaid,
            paymentSource: _isPaid ? _source : 'unpaid',
            ownerId: _isPaid && _source == 'owner' ? _ownerId : null,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = _sector == 'bill' ? _billCats : _expCats;
    if (!cats.contains(_category)) _category = cats.first;

    return AlertDialog(
      title: Text(
        _sector == 'bill' ? 'Add Monthly Bill' : 'Add Company Expense',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[_ErrorBanner(_error!), const SizedBox(height: 10)],
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'bill',
                    label: Text('Monthly Bill'),
                  ),
                  ButtonSegment(
                    value: 'expense',
                    label: Text('Company Expense'),
                  ),
                ],
                selected: {_sector},
                onSelectionChanged: (s) => setState(() {
                  _sector = s.first;
                  _category =
                      _sector == 'bill' ? _billCats.first : _expCats.first;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category *'),
                items: [
                  for (final c in cats) DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: _sector == 'bill'
                      ? 'Bill Name (e.g., Dec DESCO Current Bill) *'
                      : 'Item Purchased / Cost (e.g., Office Monitor) *',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount (৳) *'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DateTile(
                      label: 'Date',
                      value: _date,
                      onPick: (d) => setState(() => _date = d),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Paid Now', style: TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  _isPaid
                      ? 'Deducts from Cash Box / Owner now'
                      : 'Marks as Unpaid / Previous Bill Due until paid',
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: _isPaid,
                onChanged: (v) => setState(() => _isPaid = v),
              ),
              if (_isPaid) ...[
                const SizedBox(height: 6),
                _PaymentSourceSelector(
                  source: _source,
                  owners: widget.owners,
                  selectedOwnerId: _ownerId,
                  onSourceChanged: (s) => setState(() => _source = s),
                  onOwnerChanged: (id) => setState(() => _ownerId = id),
                ),
              ],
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
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}

Future<bool> showMarkBillPaidDialog(
  BuildContext context,
  WidgetRef ref, {
  required BillExpenseRecord bill,
  required List<OwnerLedgerSummary> owners,
}) async {
  var source = 'company_box';
  var ownerId = owners.isNotEmpty ? owners.first.id : null;
  var date = DateTime.now();

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Pay Bill • ${bill.title}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Amount: ${bill.amount.format()}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              _PaymentSourceSelector(
                source: source,
                owners: owners,
                selectedOwnerId: ownerId,
                onSourceChanged: (s) => setState(() => source = s),
                onOwnerChanged: (id) => setState(() => ownerId = id),
              ),
              const SizedBox(height: 10),
              _DateTile(
                label: 'Paid Date',
                value: date,
                onPick: (d) => setState(() => date = d),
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
              await ref.read(unifiedRepositoryProvider).markBillPaid(
                    billId: bill.id,
                    paidDate: date,
                    paymentSource: source,
                    ownerId: source == 'owner' ? ownerId : null,
                  );
              invalidateAllUnifiedProviders(ref.invalidate);
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
            child: const Text('Mark Paid'),
          ),
        ],
      ),
    ),
  );
  return ok ?? false;
}
