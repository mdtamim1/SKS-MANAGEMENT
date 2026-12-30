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

List<OwnerSplitAllocation> computeEqualOwnerSplits(
  int totalPaisa,
  List<OwnerLedgerSummary> owners,
) {
  if (owners.isEmpty || totalPaisa <= 0) return const [];
  final n = owners.length;
  final base = totalPaisa ~/ n;
  final rem = totalPaisa % n;
  return [
    for (var i = 0; i < n; i++)
      OwnerSplitAllocation(
        ownerId: owners[i].id,
        ownerName: owners[i].name,
        amountPaisa: base + (i < rem ? 1 : 0),
      ),
  ];
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.negativeBg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: p.negative.withValues(alpha: 0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 16, color: p.negative),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: p.negative, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _InsufficientBalanceBanner extends StatelessWidget {
  const _InsufficientBalanceBanner({
    required this.sourceName,
    required this.availablePaisa,
    required this.requiredPaisa,
  });

  final String sourceName;
  final int availablePaisa;
  final int requiredPaisa;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.negativeBg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: p.negative),
      ),
      child: Row(
        children: [
          Icon(Icons.account_balance_wallet_outlined,
              size: 16, color: p.negative),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Insufficient Balance in $sourceName • Available: ${Money(availablePaisa).format()}, Required: ${Money(requiredPaisa).format()}',
              style: TextStyle(
                color: p.negative,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String? _validateTotpCode(String raw) {
  final t = raw.trim();
  if (!RegExp(r'^\d{6}$').hasMatch(t)) {
    return 'Enter a valid 6-digit Google Authenticator code.';
  }
  return null;
}

class _TotpVerificationField extends StatelessWidget {
  const _TotpVerificationField({
    required this.controller,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: p.brass.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 16, color: p.brass),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Google Authenticator verification is required for all financial settlements.',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('settlement_totp_field'),
            controller: controller,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textInputAction: TextInputAction.done,
            onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
            decoration: const InputDecoration(
              labelText: '6-Digit Google Authenticator Code *',
              hintText: '123456',
              counterText: '',
              prefixIcon: Icon(Icons.pin_outlined, size: 18),
            ),
          ),
        ],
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
    required this.companyBoxBalancePaisa,
    required this.selectedOwnerId,
    required this.onSourceChanged,
    required this.onOwnerChanged,
  });

  final String source; // 'company_box' | 'owner'
  final List<OwnerLedgerSummary> owners;
  final int companyBoxBalancePaisa;
  final String? selectedOwnerId;
  final ValueChanged<String> onSourceChanged;
  final ValueChanged<String?> onOwnerChanged;

  @override
  Widget build(BuildContext context) {
    final activeOwners = owners.where((o) => o.isActive).toList();
    final effectiveOwnerId = activeOwners.any((o) => o.id == selectedOwnerId)
        ? selectedOwnerId
        : (activeOwners.isNotEmpty ? activeOwners.first.id : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: source,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Pay From'),
          items: [
            DropdownMenuItem(
              value: 'company_box',
              child: Text(
                'Company Cash Box (Avail: ${Money(companyBoxBalancePaisa).format()})',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (activeOwners.isNotEmpty)
              const DropdownMenuItem(
                value: 'owner',
                child: Text('Owner Balance', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onSourceChanged(v);
          },
        ),
        if (source == 'owner' && activeOwners.isNotEmpty) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: effectiveOwnerId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Select Owner *'),
            items: [
              for (final o in activeOwners)
                DropdownMenuItem(
                  value: o.id,
                  child: Text(
                    '${o.name} (Avail: ${o.currentBalance.format()})',
                    overflow: TextOverflow.ellipsis,
                  ),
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
// 0. Google Authenticator History Delete Verification Dialog (#8)
// ---------------------------------------------------------------------------
Future<bool> showVerifyTotpDeleteDialog(
  BuildContext context,
  WidgetRef ref, {
  required String
      entityType, // 'owner_txn' | 'staff_txn' | 'work_txn' | 'bill_expense' | 'staff_person' | 'owner_person' | 'work'
  required String entryId,
  required String entryTitle,
  required String amountText,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _TotpDeleteDialog(
      ref: ref,
      entityType: entityType,
      entryId: entryId,
      entryTitle: entryTitle,
      amountText: amountText,
    ),
  );
  return res ?? false;
}

class _TotpDeleteDialog extends StatefulWidget {
  const _TotpDeleteDialog({
    required this.ref,
    required this.entityType,
    required this.entryId,
    required this.entryTitle,
    required this.amountText,
  });

  final WidgetRef ref;
  final String entityType;
  final String entryId;
  final String entryTitle;
  final String amountText;

  @override
  State<_TotpDeleteDialog> createState() => _TotpDeleteDialogState();
}

class _TotpDeleteDialogState extends State<_TotpDeleteDialog> {
  final _codeCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter a 6-digit Google Authenticator code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).deleteWithTotp(
            entityType: widget.entityType,
            entryId: widget.entryId,
            totpCode: code,
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.security_outlined, size: 20),
          SizedBox(width: 8),
          Expanded(child: Text('Google Authenticator Required')),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                    widget.entryTitle,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    (widget.entityType == 'staff_person' ||
                            widget.entityType == 'owner_person')
                        ? '${widget.amountText} • Discontinues this profile from the active list. All historical transactions & totals remain 100% intact.'
                        : widget.entityType == 'work'
                            ? 'Contract: ${widget.amountText} • Permanently removes this work and its entries from ledgers.'
                            : 'Amount: ${widget.amountText} • Deleting permanently updates all ledgers.',
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null) ...[
              _ErrorBanner(_error!),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _codeCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _busy ? null : _submit(),
              decoration: const InputDecoration(
                labelText: '6-Digit Google Authenticator Code *',
                hintText: '123456',
                prefixIcon: Icon(Icons.pin_outlined, size: 18),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: p.negative,
            foregroundColor: const Color(0xFFFFFFFF),
          ),
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Verifying...' : 'Verify & Delete'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Add Owner, Owner Ledger Transaction & Owner-to-Owner Transfer (#2, #3, #4)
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
  final _addressCtrl = TextEditingController();
  final _openingCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  bool _openingIsPayable = false;
  bool _saving = false;
  String? _error;

  bool get _needsTotp => tryParseMoney(_openingCtrl.text).paisa != 0;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _openingCtrl.dispose();
    _notesCtrl.dispose();
    _totpCtrl.dispose();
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
    if (opening != 0) {
      final totpErr = _validateTotpCode(_totpCtrl.text);
      if (totpErr != null) {
        setState(() => _error = totpErr);
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).createOwner(
            name: name,
            phone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            address: _addressCtrl.text.trim().isEmpty
                ? null
                : _addressCtrl.text.trim(),
            openingBalancePaisa: opening,
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: opening != 0 ? _totpCtrl.text.trim() : null,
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
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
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
              TextField(
                controller: _addressCtrl,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Owner Address (Optional)',
                  hintText: 'House, Road, Area, City',
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                      value: false, label: Text('Previous Receivable +')),
                  ButtonSegment(value: true, label: Text('Previous Payable −')),
                ],
                selected: {_openingIsPayable},
                onSelectionChanged: (s) =>
                    setState(() => _openingIsPayable = s.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _openingCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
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
              if (_needsTotp) ...[
                const SizedBox(height: 12),
                _TotpVerificationField(
                  controller: _totpCtrl,
                  onSubmitted: _saving ? null : _submit,
                ),
              ],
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

Future<bool> showEditOwnerProfileDialog(
  BuildContext context,
  WidgetRef ref, {
  required OwnerLedgerSummary owner,
}) async {
  final nameCtrl = TextEditingController(text: owner.name);
  final phoneCtrl = TextEditingController(text: owner.phone ?? '');
  final addrCtrl = TextEditingController(text: owner.address ?? '');
  final notesCtrl = TextEditingController(text: owner.notes ?? '');
  String? err;
  var saving = false;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Edit Owner Info • ${owner.name}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (err != null) ...[
                  _ErrorBanner(err!),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Owner Name *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone (Optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addrCtrl,
                  maxLines: 2,
                  minLines: 1,
                  decoration: const InputDecoration(labelText: 'Address (Optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) {
                      setState(() => err = 'Owner name is required.');
                      return;
                    }
                    setState(() {
                      saving = true;
                      err = null;
                    });
                    try {
                      await ref
                          .read(unifiedRepositoryProvider)
                          .updateOwnerProfile(
                            ownerId: owner.id,
                            name: name,
                            phone: phoneCtrl.text.trim().isEmpty
                                ? null
                                : phoneCtrl.text.trim(),
                            address: addrCtrl.text.trim().isEmpty
                                ? null
                                : addrCtrl.text.trim(),
                            notes: notesCtrl.text.trim().isEmpty
                                ? null
                                : notesCtrl.text.trim(),
                          );
                      invalidateAllUnifiedProviders(ref.invalidate);
                      if (ctx.mounted) Navigator.of(ctx).pop(true);
                    } catch (e) {
                      setState(() {
                        saving = false;
                        err = e.toString();
                      });
                    }
                  },
            child: Text(saving ? 'Saving...' : 'Save Changes'),
          ),
        ],
      ),
    ),
  );
  nameCtrl.dispose();
  phoneCtrl.dispose();
  addrCtrl.dispose();
  notesCtrl.dispose();
  return ok ?? false;
}

Future<bool> showOwnerTxnDialog(
  BuildContext context,
  WidgetRef ref, {
  required OwnerLedgerSummary owner,
  required String initialType,
}) async {
  final box =
      ref.read(companyBoxProvider).asData?.value ?? CompanyBoxDashboard.empty;
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _OwnerTxnDialog(
      ref: ref,
      owner: owner,
      initialType: initialType,
      companyBoxBalancePaisa: box.companyCashBalancePaisa,
    ),
  );
  return res ?? false;
}

class _OwnerTxnDialog extends StatefulWidget {
  const _OwnerTxnDialog({
    required this.ref,
    required this.owner,
    required this.initialType,
    required this.companyBoxBalancePaisa,
  });

  final WidgetRef ref;
  final OwnerLedgerSummary owner;
  final String initialType;
  final int companyBoxBalancePaisa;

  @override
  State<_OwnerTxnDialog> createState() => _OwnerTxnDialogState();
}

class _OwnerTxnDialogState extends State<_OwnerTxnDialog> {
  final _amountCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  late String _txType;
  String _withdrawSource = 'company_box';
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
    _totpCtrl.dispose();
    super.dispose();
  }

  int get _enteredPaisa => tryParseMoney(_amountCtrl.text).paisa;

  bool get _hasInsufficientWithdraw {
    if (_txType != 'withdraw' || _enteredPaisa <= 0) return false;
    final avail = _withdrawSource == 'company_box'
        ? widget.companyBoxBalancePaisa
        : widget.owner.currentBalancePaisa;
    return avail < _enteredPaisa;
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
    if (_txType == 'withdraw') {
      final avail = _withdrawSource == 'company_box'
          ? widget.companyBoxBalancePaisa
          : widget.owner.currentBalancePaisa;
      if (avail < paisa) {
        final srcName = _withdrawSource == 'company_box'
            ? 'Company Dashboard Cash Box'
            : '${widget.owner.name} Balance';
        setState(
          () => _error =
              'Insufficient Balance in $srcName (Available: ${Money(avail).format()}, Required: ${Money(paisa).format()}).',
        );
        return;
      }
    }
    final totpErr = _validateTotpCode(_totpCtrl.text);
    if (totpErr != null) {
      setState(() => _error = totpErr);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).addOwnerTxn(
            ownerId: widget.owner.id,
            txType: _txType,
            amountPaisa: paisa,
            txDate: _date,
            paymentSource:
                _txType == 'withdraw' ? _withdrawSource : 'owner_balance',
            title:
                _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: _totpCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final availForWithdraw = _withdrawSource == 'company_box'
        ? widget.companyBoxBalancePaisa
        : widget.owner.currentBalancePaisa;
    final srcLabel = _withdrawSource == 'company_box'
        ? 'Company Dashboard Cash Box'
        : '${widget.owner.name} Personal Balance';

    return AlertDialog(
      title: Text('${widget.owner.name} • Ledger Entry'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _txType,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Entry Type *'),
                items: const [
                  DropdownMenuItem(value: 'deposit', child: Text('Deposit Money')),
                  DropdownMenuItem(
                      value: 'withdraw', child: Text('Withdraw Money')),
                  DropdownMenuItem(
                      value: 'previous_receivable',
                      child: Text('Previous Receivable +')),
                  DropdownMenuItem(
                      value: 'previous_payable',
                      child: Text('Previous Payable −')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _txType = v);
                },
              ),
              if (_txType == 'withdraw') ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _withdrawSource,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Withdraw From Balance *',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'company_box',
                      child: Text(
                        'Company Cash Box (${Money(widget.companyBoxBalancePaisa).format()})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'owner_balance',
                      child: Text(
                        '${widget.owner.name} Balance (${widget.owner.currentBalance.format()})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _withdrawSource = v);
                  },
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (৳) *'),
              ),
              if (_hasInsufficientWithdraw) ...[
                const SizedBox(height: 10),
                _InsufficientBalanceBanner(
                  sourceName: srcLabel,
                  availablePaisa: availForWithdraw,
                  requiredPaisa: _enteredPaisa,
                ),
              ],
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
              const SizedBox(height: 12),
              _TotpVerificationField(
                controller: _totpCtrl,
                onSubmitted: (_saving || _hasInsufficientWithdraw) ? null : _submit,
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
          onPressed: (_saving || _hasInsufficientWithdraw) ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Verify & Save Entry'),
        ),
      ],
    );
  }
}

Future<bool> showOwnerTransferDialog(
  BuildContext context,
  WidgetRef ref, {
  required OwnerLedgerSummary fromOwner,
  required List<OwnerLedgerSummary> allOwners,
}) async {
  if (allOwners.length < 2) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Add at least two Owners to transfer or borrow money.'),
      ),
    );
    return false;
  }
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _OwnerTransferDialog(
      ref: ref,
      initialFrom: fromOwner,
      owners: allOwners,
    ),
  );
  return res ?? false;
}

class _OwnerTransferDialog extends StatefulWidget {
  const _OwnerTransferDialog({
    required this.ref,
    required this.initialFrom,
    required this.owners,
  });

  final WidgetRef ref;
  final OwnerLedgerSummary initialFrom;
  final List<OwnerLedgerSummary> owners;

  @override
  State<_OwnerTransferDialog> createState() => _OwnerTransferDialogState();
}

class _OwnerTransferDialogState extends State<_OwnerTransferDialog> {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  late String _fromId;
  late String _toId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fromId = widget.initialFrom.id;
    _toId = widget.owners.firstWhere((o) => o.id != _fromId).id;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    _totpCtrl.dispose();
    super.dispose();
  }

  OwnerLedgerSummary get _fromOwner =>
      widget.owners.firstWhere((o) => o.id == _fromId);

  int get _enteredPaisa => tryParseMoney(_amountCtrl.text).paisa;

  bool get _insufficient =>
      _enteredPaisa > 0 && _fromOwner.currentBalancePaisa < _enteredPaisa;

  void _swap() {
    setState(() {
      final oldFrom = _fromId;
      _fromId = _toId;
      _toId = oldFrom;
    });
  }

  Future<void> _submit() async {
    if (_fromId == _toId) {
      setState(() => _error = 'Choose two different owners.');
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
    if (_fromOwner.currentBalancePaisa < paisa) {
      setState(
        () => _error =
            'Insufficient Balance in ${_fromOwner.name} (${_fromOwner.currentBalance.format()}).',
      );
      return;
    }
    final totpErr = _validateTotpCode(_totpCtrl.text);
    if (totpErr != null) {
      setState(() => _error = totpErr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).transferBetweenOwners(
            fromOwnerId: _fromId,
            toOwnerId: _toId,
            amountPaisa: paisa,
            txDate: _date,
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: _totpCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final toCandidates = widget.owners.where((o) => o.id != _fromId).toList();
    if (!toCandidates.any((o) => o.id == _toId)) {
      _toId = toCandidates.first.id;
    }

    return AlertDialog(
      title: const Text('Owner-to-Owner Transfer / Borrow'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _fromId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'From Owner *'),
                items: [
                  for (final o in widget.owners)
                    DropdownMenuItem(
                      value: o.id,
                      child: Text(
                        '${o.name} (Avail: ${o.currentBalance.format()})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _fromId = v;
                    if (_toId == _fromId) {
                      _toId = widget.owners.firstWhere((o) => o.id != _fromId).id;
                    }
                  });
                },
              ),
              Center(
                child: TextButton.icon(
                  onPressed: _swap,
                  icon: const Icon(Icons.swap_vert, size: 18),
                  label: const Text('Swap Sender / Receiver'),
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: _toId,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'To Owner (Recipient) *'),
                items: [
                  for (final o in toCandidates)
                    DropdownMenuItem(
                      value: o.id,
                      child: Text(
                        '${o.name} (Bal: ${o.currentBalance.format()})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _toId = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    const InputDecoration(labelText: 'Transfer Amount (৳) *'),
              ),
              if (_insufficient) ...[
                const SizedBox(height: 10),
                _InsufficientBalanceBanner(
                  sourceName: _fromOwner.name,
                  availablePaisa: _fromOwner.currentBalancePaisa,
                  requiredPaisa: _enteredPaisa,
                ),
              ],
              const SizedBox(height: 10),
              _DateTile(
                label: 'Transfer Date',
                value: _date,
                onPick: (d) => setState(() => _date = d),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Reason / Notes (e.g., Loan / Borrow)',
                ),
              ),
              const SizedBox(height: 12),
              _TotpVerificationField(
                controller: _totpCtrl,
                onSubmitted: (_saving || _insufficient) ? null : _submit,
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
          onPressed: (_saving || _insufficient) ? null : _submit,
          child: Text(_saving ? 'Transferring...' : 'Verify & Confirm Transfer'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Add Staff / Manager & Salary Payment with Owner Split (#1, #2)
// ---------------------------------------------------------------------------
Future<bool> showAddStaffDialog(
  BuildContext context,
  WidgetRef ref, {
  required String roleType,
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
  final _addressCtrl = TextEditingController();
  final _salaryCtrl = TextEditingController();
  final _openingCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  bool _openingIsAdvance = false;
  DateTime _joinDate = DateTime.now();
  bool _saving = false;
  String? _error;

  bool get _needsTotp =>
      tryParseMoney(_salaryCtrl.text).paisa > 0 ||
      tryParseMoney(_openingCtrl.text).paisa != 0;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _desigCtrl.dispose();
    _addressCtrl.dispose();
    _salaryCtrl.dispose();
    _openingCtrl.dispose();
    _notesCtrl.dispose();
    _totpCtrl.dispose();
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
    if (salaryPaisa > 0 || openingPaisa != 0) {
      final totpErr = _validateTotpCode(_totpCtrl.text);
      if (totpErr != null) {
        setState(() => _error = totpErr);
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).createStaff(
            roleType: widget.roleType,
            fullName: name,
            phone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            designation:
                _desigCtrl.text.trim().isEmpty ? null : _desigCtrl.text.trim(),
            address: _addressCtrl.text.trim().isEmpty
                ? null
                : _addressCtrl.text.trim(),
            monthlySalaryPaisa: salaryPaisa,
            joinDate: _joinDate,
            openingDuePaisa: openingPaisa,
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: (salaryPaisa > 0 || openingPaisa != 0)
                ? _totpCtrl.text.trim()
                : null,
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
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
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
                controller: _addressCtrl,
                maxLines: 2,
                minLines: 1,
                decoration: InputDecoration(
                  labelText: '$roleLabel Address (Optional)',
                  hintText: 'House, Road, Area, City',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _salaryCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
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
                onChanged: (_) => setState(() {}),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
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
              if (_needsTotp) ...[
                const SizedBox(height: 12),
                _TotpVerificationField(
                  controller: _totpCtrl,
                  onSubmitted: _saving ? null : _submit,
                ),
              ],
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
  return showEditStaffProfileDialog(context, ref, person: person);
}

Future<bool> showEditStaffProfileDialog(
  BuildContext context,
  WidgetRef ref, {
  required StaffLedgerSummary person,
}) async {
  final nameCtrl = TextEditingController(text: person.fullName);
  final phoneCtrl = TextEditingController(text: person.phone ?? '');
  final desigCtrl = TextEditingController(text: person.designation ?? '');
  final addrCtrl = TextEditingController(text: person.address ?? '');
  final rateCtrl = TextEditingController(
    text: (person.monthlySalaryPaisa / 100).toStringAsFixed(2),
  );
  final notesCtrl = TextEditingController(text: person.notes ?? '');
  final totpCtrl = TextEditingController();
  String? err;
  var saving = false;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final rateChanged =
            tryParseMoney(rateCtrl.text).paisa != person.monthlySalaryPaisa;
        return AlertDialog(
        title: Text('Edit Profile & Salary • ${person.fullName}'),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (err != null) ...[
                  _ErrorBanner(err!),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name *'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Phone'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: desigCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Designation'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addrCtrl,
                  maxLines: 2,
                  minLines: 1,
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rateCtrl,
                  onChanged: (_) => setState(() {}),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Monthly Salary Rate (৳) *',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
                if (rateChanged) ...[
                  const SizedBox(height: 12),
                  _TotpVerificationField(
                    controller: totpCtrl,
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    final fullName = nameCtrl.text.trim();
                    if (fullName.isEmpty) {
                      setState(() => err = 'Full name is required.');
                      return;
                    }
                    int paisa;
                    try {
                      paisa = Money.parse(rateCtrl.text).paisa;
                    } catch (_) {
                      setState(() => err = 'Enter a valid salary amount.');
                      return;
                    }
                    if (paisa < 0) {
                      setState(() => err = 'Salary cannot be negative.');
                      return;
                    }
                    final needsAuth = paisa != person.monthlySalaryPaisa;
                    if (needsAuth) {
                      final totpErr = _validateTotpCode(totpCtrl.text);
                      if (totpErr != null) {
                        setState(() => err = totpErr);
                        return;
                      }
                    }
                    setState(() {
                      saving = true;
                      err = null;
                    });
                    try {
                      await ref
                          .read(unifiedRepositoryProvider)
                          .updateStaffProfile(
                            personId: person.id,
                            fullName: fullName,
                            phone: phoneCtrl.text.trim().isEmpty
                                ? null
                                : phoneCtrl.text.trim(),
                            designation: desigCtrl.text.trim().isEmpty
                                ? null
                                : desigCtrl.text.trim(),
                            address: addrCtrl.text.trim().isEmpty
                                ? null
                                : addrCtrl.text.trim(),
                            monthlySalaryPaisa: paisa,
                            notes: notesCtrl.text.trim().isEmpty
                                ? null
                                : notesCtrl.text.trim(),
                            requireTotp: needsAuth,
                            totpCode: needsAuth ? totpCtrl.text.trim() : null,
                          );
                      invalidateAllUnifiedProviders(ref.invalidate);
                      if (ctx.mounted) Navigator.of(ctx).pop(true);
                    } catch (e) {
                      setState(() {
                        saving = false;
                        err = e.toString();
                      });
                    }
                  },
            child: Text(saving ? 'Saving...' : 'Save Changes'),
          ),
        ],
      );
      },
    ),
  );
  nameCtrl.dispose();
  phoneCtrl.dispose();
  desigCtrl.dispose();
  addrCtrl.dispose();
  rateCtrl.dispose();
  notesCtrl.dispose();
  totpCtrl.dispose();
  return ok ?? false;
}

Future<bool> showStaffTxnDialog(
  BuildContext context,
  WidgetRef ref, {
  required StaffLedgerSummary person,
  required List<OwnerLedgerSummary> owners,
  required String initialType,
}) async {
  final box =
      ref.read(companyBoxProvider).asData?.value ?? CompanyBoxDashboard.empty;
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _StaffTxnDialog(
      ref: ref,
      person: person,
      owners: owners,
      initialType: initialType,
      companyBoxBalancePaisa: box.companyCashBalancePaisa,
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
    required this.companyBoxBalancePaisa,
  });

  final WidgetRef ref;
  final StaffLedgerSummary person;
  final List<OwnerLedgerSummary> owners;
  final String initialType;
  final int companyBoxBalancePaisa;

  @override
  State<_StaffTxnDialog> createState() => _StaffTxnDialogState();
}

class _StaffTxnDialogState extends State<_StaffTxnDialog> {
  late final TextEditingController _amountCtrl;
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  late String _txType;
  String _source = 'company_box';
  bool _customOwnerSplit = false; // false = Equal Split across all owners (#1)
  late final Map<String, TextEditingController> _splitCtrls;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _txType = widget.initialType;
    final defaultAmt =
        (_txType == 'salary_payment' && widget.person.pendingBalancePaisa > 0)
            ? (widget.person.pendingBalancePaisa / 100).toStringAsFixed(2)
            : '';
    _amountCtrl = TextEditingController(text: defaultAmt);
    _splitCtrls = {
      for (final o in widget.owners) o.id: TextEditingController(),
    };
    _seedCustomSplitsFromEqual();
  }

  List<OwnerLedgerSummary> get _activeOwners =>
      widget.owners.where((o) => o.isActive).toList();

  void _seedCustomSplitsFromEqual() {
    final total = tryParseMoney(_amountCtrl.text).paisa;
    final eq = computeEqualOwnerSplits(total, _activeOwners);
    for (final s in eq) {
      _splitCtrls[s.ownerId]?.text = (s.amountPaisa / 100).toStringAsFixed(2);
    }
    if (eq.isEmpty) {
      for (final c in _splitCtrls.values) {
        c.text = '';
      }
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _totpCtrl.dispose();
    for (final c in _splitCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  int get _enteredPaisa => tryParseMoney(_amountCtrl.text).paisa;

  List<OwnerSplitAllocation> _currentOwnerSplits() {
    final activeOwners = _activeOwners;
    if (!_customOwnerSplit) {
      return computeEqualOwnerSplits(_enteredPaisa, activeOwners);
    }
    return [
      for (final o in activeOwners)
        OwnerSplitAllocation(
          ownerId: o.id,
          ownerName: o.name,
          amountPaisa: tryParseMoney(_splitCtrls[o.id]?.text ?? '').paisa,
        ),
    ];
  }

  String? _balanceFailureMessage() {
    if (_txType == 'previous_due' || _enteredPaisa <= 0) return null;
    if (_source == 'company_box') {
      if (widget.companyBoxBalancePaisa < _enteredPaisa) {
        return 'Company Cash Box has ${Money(widget.companyBoxBalancePaisa).format()}, required ${Money(_enteredPaisa).format()}';
      }
      return null;
    }
    if (widget.owners.isEmpty) {
      return 'Add at least one Owner before paying from Owner balance.';
    }
    final splits = _currentOwnerSplits();
    if (_customOwnerSplit) {
      final sum = splits.fold<int>(0, (s, a) => s + a.amountPaisa);
      if (sum != _enteredPaisa) {
        return 'Custom split total (${Money(sum).format()}) must equal Amount (${Money(_enteredPaisa).format()}).';
      }
    }
    for (final sp in splits) {
      if (sp.amountPaisa <= 0) continue;
      final owner = widget.owners.firstWhere((o) => o.id == sp.ownerId);
      if (owner.currentBalancePaisa < sp.amountPaisa) {
        return 'Insufficient Balance in ${owner.name}: Available ${owner.currentBalance.format()}, Split share ${Money(sp.amountPaisa).format()}';
      }
    }
    return null;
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
    final failMsg = _balanceFailureMessage();
    if (failMsg != null) {
      setState(() => _error = failMsg);
      return;
    }
    final totpErr = _validateTotpCode(_totpCtrl.text);
    if (totpErr != null) {
      setState(() => _error = totpErr);
      return;
    }

    final splits = useSource == 'owner'
        ? _currentOwnerSplits().where((s) => s.amountPaisa > 0).toList()
        : null;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).addStaffTxn(
            personId: widget.person.id,
            txType: _txType,
            amountPaisa: paisa,
            txDate: _date,
            paymentSource: useSource,
            ownerSplits: _customOwnerSplit ? splits : null,
            title:
                _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: _totpCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final splits = _source == 'owner' && _txType != 'previous_due'
        ? _currentOwnerSplits()
        : const <OwnerSplitAllocation>[];
    final liveProblem = _balanceFailureMessage();
    final splitSum = splits.fold<int>(0, (s, a) => s + a.amountPaisa);

    return AlertDialog(
      title: Text('${widget.person.fullName} • Entry'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Current Pending Balance:',
                        style: TextStyle(fontSize: 12, color: p.textSecondary),
                      ),
                    ),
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
                isExpanded: true,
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
                onChanged: (_) {
                  if (!_customOwnerSplit) {
                    _seedCustomSplitsFromEqual();
                  }
                  setState(() {});
                },
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (৳) *'),
              ),
              if (_txType != 'previous_due') ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _source,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Pay From'),
                  items: [
                    DropdownMenuItem(
                      value: 'company_box',
                      child: Text(
                        'Company Cash Box (Avail: ${Money(widget.companyBoxBalancePaisa).format()})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_activeOwners.isNotEmpty)
                      DropdownMenuItem(
                        value: 'owner',
                        child: Text(
                          'Owner Balance(s) (${_activeOwners.length} Active Owners)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _source = v);
                  },
                ),
                if (_source == 'owner' && _activeOwners.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                          value: false, label: Text('Equal Split (All)')),
                      ButtonSegment(
                          value: true, label: Text('Custom per Owner')),
                    ],
                    selected: {_customOwnerSplit},
                    onSelectionChanged: (s) {
                      setState(() {
                        _customOwnerSplit = s.first;
                        if (_customOwnerSplit) _seedCustomSplitsFromEqual();
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _customOwnerSplit
                                    ? 'ENTER DEDUCTION PER OWNER'
                                    : 'AUTO EQUAL SPLIT ACROSS OWNERS',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: p.textMuted,
                                ),
                              ),
                            ),
                            Text(
                              'Total: ${Money(splitSum).format()}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: splitSum == _enteredPaisa
                                    ? p.positive
                                    : p.negative,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final o in _activeOwners) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: _customOwnerSplit
                                ? Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              o.name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13),
                                            ),
                                            Text(
                                              'Avail: ${o.currentBalance.format()}',
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  color: o.currentBalancePaisa <= 0
                                                      ? p.negative
                                                      : p.textSecondary),
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(
                                        width: 130,
                                        child: TextField(
                                          controller: _splitCtrls[o.id],
                                          onChanged: (_) => setState(() {}),
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            labelText: '৳ Cut',
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${o.name} (Avail: ${o.currentBalance.format()})',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                      Builder(builder: (_) {
                                        final amt = splits
                                            .firstWhere((s) => s.ownerId == o.id,
                                                orElse: () => OwnerSplitAllocation(
                                                    ownerId: o.id,
                                                    ownerName: o.name,
                                                    amountPaisa: 0))
                                            .amountPaisa;
                                        final short =
                                            amt > 0 && o.currentBalancePaisa < amt;
                                        return Text(
                                          '−${Money(amt).format()}${short ? ' (Insufficient)' : ''}',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color:
                                                short ? p.negative : p.textPrimary,
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (liveProblem != null) ...[
                  const SizedBox(height: 10),
                  _ErrorBanner(liveProblem),
                ],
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
                decoration:
                    const InputDecoration(labelText: 'Description (Optional)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 12),
              _TotpVerificationField(
                controller: _totpCtrl,
                onSubmitted: (_saving || liveProblem != null) ? null : _submit,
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
          onPressed: (_saving || liveProblem != null) ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Verify & Confirm'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Create Work, Edit Contract/Work (while active) & Work Transactions (#2,#5,#6)
// ---------------------------------------------------------------------------
Future<bool> showCreateWorkDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<OwnerLedgerSummary> owners,
}) async {
  final box =
      ref.read(companyBoxProvider).asData?.value ?? CompanyBoxDashboard.empty;
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _CreateWorkDialog(
      ref: ref,
      owners: owners,
      companyBoxBalancePaisa: box.companyCashBalancePaisa,
    ),
  );
  return res ?? false;
}

class _CreateWorkDialog extends StatefulWidget {
  const _CreateWorkDialog({
    required this.ref,
    required this.owners,
    required this.companyBoxBalancePaisa,
  });
  final WidgetRef ref;
  final List<OwnerLedgerSummary> owners;
  final int companyBoxBalancePaisa;

  @override
  State<_CreateWorkDialog> createState() => _CreateWorkDialogState();
}

class _CreateWorkDialogState extends State<_CreateWorkDialog> {
  final _titleCtrl = TextEditingController();
  final _clientCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _clientAddressCtrl = TextEditingController();
  final _contractCtrl = TextEditingController();
  final _advanceCtrl = TextEditingController();
  final _expenseCtrl = TextEditingController();
  final _prevDueCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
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
    _clientAddressCtrl.dispose();
    _contractCtrl.dispose();
    _advanceCtrl.dispose();
    _expenseCtrl.dispose();
    _prevDueCtrl.dispose();
    _notesCtrl.dispose();
    _totpCtrl.dispose();
    super.dispose();
  }

  (bool, String, int, int) _checkExpenseBalance() {
    final exp = tryParseMoney(_expenseCtrl.text).paisa;
    if (exp <= 0) return (false, '', 0, 0);
    if (_expSource == 'company_box') {
      final avail =
          widget.companyBoxBalancePaisa + tryParseMoney(_advanceCtrl.text).paisa;
      return (avail < exp, 'Company Cash Box', avail, exp);
    }
    if (_ownerId == null) return (true, 'Owner', 0, exp);
    final o = widget.owners.firstWhere((e) => e.id == _ownerId);
    return (o.currentBalancePaisa < exp, o.name, o.currentBalancePaisa, exp);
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
    final (short, srcName, avail, req) = _checkExpenseBalance();
    if (short) {
      setState(
        () => _error =
            'Insufficient Balance in $srcName (Available: ${Money(avail).format()}, Required: ${Money(req).format()}).',
      );
      return;
    }
    final totpErr = _validateTotpCode(_totpCtrl.text);
    if (totpErr != null) {
      setState(() => _error = totpErr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).createWork(
            title: title,
            clientName:
                _clientCtrl.text.trim().isEmpty ? null : _clientCtrl.text.trim(),
            clientPhone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            clientAddress: _clientAddressCtrl.text.trim().isEmpty
                ? null
                : _clientAddressCtrl.text.trim(),
            contractAmountPaisa: contractPaisa,
            openingDuePaisa: prevDuePaisa,
            workDate: _workDate,
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            initialExpensePaisa: expPaisa,
            initialExpenseSource: _expSource,
            initialOwnerId: _expSource == 'owner' ? _ownerId : null,
            clientAdvancePaisa: advancePaisa,
            totpCode: _totpCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final contract = tryParseMoney(_contractCtrl.text).paisa;
    final advance = tryParseMoney(_advanceCtrl.text).paisa;
    final exp = tryParseMoney(_expenseCtrl.text).paisa;
    final prevDue = tryParseMoney(_prevDueCtrl.text).paisa;
    final profit = contract - exp;
    final remainingDue = contract + prevDue - advance;
    final (short, srcName, avail, req) = _checkExpenseBalance();

    return AlertDialog(
      title: const Text('New Work'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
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
                      decoration:
                          const InputDecoration(labelText: 'Client / Party'),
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
              TextField(
                controller: _clientAddressCtrl,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Client Address (Optional)',
                  hintText: 'House, Road, Area, City',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _contractCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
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
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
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
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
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
                  companyBoxBalancePaisa: widget.companyBoxBalancePaisa + advance,
                  selectedOwnerId: _ownerId,
                  onSourceChanged: (s) => setState(() => _expSource = s),
                  onOwnerChanged: (id) => setState(() => _ownerId = id),
                ),
                if (short) ...[
                  const SizedBox(height: 10),
                  _InsufficientBalanceBanner(
                    sourceName: srcName,
                    availablePaisa: avail,
                    requiredPaisa: req,
                  ),
                ],
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: profit >= 0 ? p.positiveBg : p.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(
                    color: (profit >= 0 ? p.positive : p.negative)
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Auto Net Profit (Contract − Expense)',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          Money(profit).format(showPlusSign: true),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: profit >= 0 ? p.positive : p.negative,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Remaining Client Due',
                            style:
                                TextStyle(fontSize: 11.5, color: p.textSecondary),
                          ),
                        ),
                        const SizedBox(width: 8),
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
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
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
              const SizedBox(height: 12),
              _TotpVerificationField(
                controller: _totpCtrl,
                onSubmitted: (_saving || short) ? null : _submit,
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
          onPressed: (_saving || short) ? null : _submit,
          child: Text(_saving ? 'Creating...' : 'Verify & Create Work'),
        ),
      ],
    );
  }
}

Future<bool> showEditWorkDialog(
  BuildContext context,
  WidgetRef ref, {
  required WorkLedgerSummary work,
}) async {
  if (work.isCompleted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Completed work is locked and cannot be edited.'),
      ),
    );
    return false;
  }
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _EditWorkDialog(ref: ref, work: work),
  );
  return res ?? false;
}

class _EditWorkDialog extends StatefulWidget {
  const _EditWorkDialog({required this.ref, required this.work});
  final WidgetRef ref;
  final WorkLedgerSummary work;

  @override
  State<_EditWorkDialog> createState() => _EditWorkDialogState();
}

class _EditWorkDialogState extends State<_EditWorkDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _clientCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _clientAddressCtrl;
  late final TextEditingController _contractCtrl;
  late final TextEditingController _notesCtrl;
  final _totpCtrl = TextEditingController();
  late DateTime _workDate;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.work.title);
    _clientCtrl = TextEditingController(text: widget.work.clientName ?? '');
    _phoneCtrl = TextEditingController(text: widget.work.clientPhone ?? '');
    _clientAddressCtrl =
        TextEditingController(text: widget.work.clientAddress ?? '');
    _contractCtrl = TextEditingController(
      text: (widget.work.contractAmountPaisa / 100).toStringAsFixed(2),
    );
    _notesCtrl = TextEditingController(text: widget.work.notes ?? '');
    _workDate = DateTime.tryParse(widget.work.workDate) ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _clientCtrl.dispose();
    _phoneCtrl.dispose();
    _clientAddressCtrl.dispose();
    _contractCtrl.dispose();
    _notesCtrl.dispose();
    _totpCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Work title is required.');
      return;
    }
    int contractPaisa;
    try {
      contractPaisa = Money.parse(_contractCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid contract amount.');
      return;
    }
    if (contractPaisa < 0) {
      setState(() => _error = 'Contract amount cannot be negative.');
      return;
    }
    final totpErr = _validateTotpCode(_totpCtrl.text);
    if (totpErr != null) {
      setState(() => _error = totpErr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(unifiedRepositoryProvider).updateWork(
            workId: widget.work.id,
            title: title,
            clientName:
                _clientCtrl.text.trim().isEmpty ? null : _clientCtrl.text.trim(),
            clientPhone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            clientAddress: _clientAddressCtrl.text.trim().isEmpty
                ? null
                : _clientAddressCtrl.text.trim(),
            contractAmountPaisa: contractPaisa,
            workDate: _workDate,
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: _totpCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final contract = tryParseMoney(_contractCtrl.text).paisa;
    final newProfit = contract - widget.work.totalExpensePaisa;
    final newDue =
        contract + widget.work.previousDuePaisa - widget.work.collectedPaisa;

    return AlertDialog(
      title: Text('Edit Work / Contract • ${widget.work.workCode}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Work Title *'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _clientCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Client / Party'),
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
              TextField(
                controller: _clientAddressCtrl,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Client Address (Optional)',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _contractCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Contract Money (৳) *',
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
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: newProfit >= 0 ? p.positiveBg : p.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(
                    color: (newProfit >= 0 ? p.positive : p.negative)
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text('Updated Net Profit',
                              style: TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          Money(newProfit).format(showPlusSign: true),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: newProfit >= 0 ? p.positive : p.negative,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text('Updated Client Due',
                              style: TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          Money(newDue).format(),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 12),
              _TotpVerificationField(
                controller: _totpCtrl,
                onSubmitted: _saving ? null : _submit,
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
          child: Text(_saving ? 'Updating...' : 'Verify & Save Changes'),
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
  required String initialType,
}) async {
  if (work.isCompleted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Completed work is locked and cannot be edited.'),
      ),
    );
    return false;
  }
  final box =
      ref.read(companyBoxProvider).asData?.value ?? CompanyBoxDashboard.empty;
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _WorkTxnDialog(
      ref: ref,
      work: work,
      owners: owners,
      initialType: initialType,
      companyBoxBalancePaisa: box.companyCashBalancePaisa,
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
    required this.companyBoxBalancePaisa,
  });

  final WidgetRef ref;
  final WorkLedgerSummary work;
  final List<OwnerLedgerSummary> owners;
  final String initialType;
  final int companyBoxBalancePaisa;

  @override
  State<_WorkTxnDialog> createState() => _WorkTxnDialogState();
}

class _WorkTxnDialogState extends State<_WorkTxnDialog> {
  final _titleCtrl = TextEditingController();
  final _catCtrl = TextEditingController();
  late final TextEditingController _amountCtrl;
  final _notesCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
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
    _totpCtrl.dispose();
    super.dispose();
  }

  (bool, String, int, int) _checkExpenseBalance() {
    if (_txType != 'work_expense') return (false, '', 0, 0);
    final amt = tryParseMoney(_amountCtrl.text).paisa;
    if (amt <= 0) return (false, '', 0, 0);
    if (_source == 'company_box') {
      return (
        widget.companyBoxBalancePaisa < amt,
        'Company Cash Box',
        widget.companyBoxBalancePaisa,
        amt,
      );
    }
    if (_ownerId == null) return (true, 'Owner', 0, amt);
    final o = widget.owners.firstWhere((e) => e.id == _ownerId);
    return (o.currentBalancePaisa < amt, o.name, o.currentBalancePaisa, amt);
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
    final (short, srcName, avail, req) = _checkExpenseBalance();
    if (short) {
      setState(
        () => _error =
            'Insufficient Balance in $srcName (Available: ${Money(avail).format()}, Required: ${Money(req).format()}).',
      );
      return;
    }
    final totpErr = _validateTotpCode(_totpCtrl.text);
    if (totpErr != null) {
      setState(() => _error = totpErr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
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
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: _totpCtrl.text.trim(),
          );
      invalidateAllUnifiedProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final (short, srcName, avail, req) = _checkExpenseBalance();
    return AlertDialog(
      title: Text('${widget.work.workCode} • ${widget.work.title}'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _txType,
                isExpanded: true,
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
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'Amount (৳) *'),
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
                  companyBoxBalancePaisa: widget.companyBoxBalancePaisa,
                  selectedOwnerId: _ownerId,
                  onSourceChanged: (s) => setState(() => _source = s),
                  onOwnerChanged: (id) => setState(() => _ownerId = id),
                ),
                if (short) ...[
                  const SizedBox(height: 10),
                  _InsufficientBalanceBanner(
                    sourceName: srcName,
                    availablePaisa: avail,
                    requiredPaisa: req,
                  ),
                ],
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 12),
              _TotpVerificationField(
                controller: _totpCtrl,
                onSubmitted: (_saving || short) ? null : _submit,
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
          onPressed: (_saving || short) ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Verify & Save'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Add Bill or Company Expense + Mark Paid with Sufficiency (#2)
// ---------------------------------------------------------------------------
Future<bool> showAddBillExpenseDialog(
  BuildContext context,
  WidgetRef ref, {
  required String initialSector,
  required List<OwnerLedgerSummary> owners,
}) async {
  final box =
      ref.read(companyBoxProvider).asData?.value ?? CompanyBoxDashboard.empty;
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _AddBillExpenseDialog(
      ref: ref,
      initialSector: initialSector,
      owners: owners,
      companyBoxBalancePaisa: box.companyCashBalancePaisa,
    ),
  );
  return res ?? false;
}

class _AddBillExpenseDialog extends StatefulWidget {
  const _AddBillExpenseDialog({
    required this.ref,
    required this.initialSector,
    required this.owners,
    required this.companyBoxBalancePaisa,
  });

  final WidgetRef ref;
  final String initialSector;
  final List<OwnerLedgerSummary> owners;
  final int companyBoxBalancePaisa;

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
  final _totpCtrl = TextEditingController();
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
    _totpCtrl.dispose();
    super.dispose();
  }

  (bool, String, int, int) _checkBalance() {
    if (!_isPaid) return (false, '', 0, 0);
    final amt = tryParseMoney(_amountCtrl.text).paisa;
    if (amt <= 0) return (false, '', 0, 0);
    if (_source == 'company_box') {
      return (
        widget.companyBoxBalancePaisa < amt,
        'Company Cash Box',
        widget.companyBoxBalancePaisa,
        amt,
      );
    }
    if (_ownerId == null) return (true, 'Owner', 0, amt);
    final o = widget.owners.firstWhere((e) => e.id == _ownerId);
    return (o.currentBalancePaisa < amt, o.name, o.currentBalancePaisa, amt);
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
    final (short, srcName, avail, req) = _checkBalance();
    if (short) {
      setState(
        () => _error =
            'Insufficient Balance in $srcName (Available: ${Money(avail).format()}, Required: ${Money(req).format()}).',
      );
      return;
    }
    final totpErr = _validateTotpCode(_totpCtrl.text);
    if (totpErr != null) {
      setState(() => _error = totpErr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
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
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            totpCode: _totpCtrl.text.trim(),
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
    final (short, srcName, avail, req) = _checkBalance();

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
              if (_error != null) ...[
                _ErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'bill', label: Text('Monthly Bill')),
                  ButtonSegment(
                      value: 'expense', label: Text('Company Expense')),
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
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category *'),
                items: [
                  for (final c in cats)
                    DropdownMenuItem(
                      value: c,
                      child: Text(c, overflow: TextOverflow.ellipsis),
                    ),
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
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'Amount (৳) *'),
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
                  companyBoxBalancePaisa: widget.companyBoxBalancePaisa,
                  selectedOwnerId: _ownerId,
                  onSourceChanged: (s) => setState(() => _source = s),
                  onOwnerChanged: (id) => setState(() => _ownerId = id),
                ),
                if (short) ...[
                  const SizedBox(height: 10),
                  _InsufficientBalanceBanner(
                    sourceName: srcName,
                    availablePaisa: avail,
                    requiredPaisa: req,
                  ),
                ],
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 12),
              _TotpVerificationField(
                controller: _totpCtrl,
                onSubmitted: (_saving || short) ? null : _submit,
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
          onPressed: (_saving || short) ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Verify & Save'),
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
  final box =
      ref.read(companyBoxProvider).asData?.value ?? CompanyBoxDashboard.empty;
  var source = 'company_box';
  var ownerId = owners.isNotEmpty ? owners.first.id : null;
  var date = DateTime.now();
  final totpCtrl = TextEditingController();
  var saving = false;
  String? error;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final avail = source == 'company_box'
            ? box.companyCashBalancePaisa
            : (ownerId != null
                ? owners
                    .firstWhere((o) => o.id == ownerId)
                    .currentBalancePaisa
                : 0);
        final srcName = source == 'company_box'
            ? 'Company Cash Box'
            : (ownerId != null
                ? owners.firstWhere((o) => o.id == ownerId).name
                : 'Owner');
        final short = avail < bill.amountPaisa;

        return AlertDialog(
          title: Text('Pay Bill • ${bill.title}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null) ...[
                    _ErrorBanner(error!),
                    const SizedBox(height: 10),
                  ],
                  Text('Amount: ${bill.amount.format()}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  _PaymentSourceSelector(
                    source: source,
                    owners: owners,
                    companyBoxBalancePaisa: box.companyCashBalancePaisa,
                    selectedOwnerId: ownerId,
                    onSourceChanged: (s) => setState(() => source = s),
                    onOwnerChanged: (id) => setState(() => ownerId = id),
                  ),
                  if (short) ...[
                    const SizedBox(height: 10),
                    _InsufficientBalanceBanner(
                      sourceName: srcName,
                      availablePaisa: avail,
                      requiredPaisa: bill.amountPaisa,
                    ),
                  ],
                  const SizedBox(height: 10),
                  _DateTile(
                    label: 'Paid Date',
                    value: date,
                    onPick: (d) => setState(() => date = d),
                  ),
                  const SizedBox(height: 12),
                  _TotpVerificationField(
                    controller: totpCtrl,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: (saving || short)
                  ? null
                  : () async {
                      final totpErr = _validateTotpCode(totpCtrl.text);
                      if (totpErr != null) {
                        setState(() => error = totpErr);
                        return;
                      }
                      setState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await ref.read(unifiedRepositoryProvider).markBillPaid(
                              billId: bill.id,
                              paidDate: date,
                              paymentSource: source,
                              ownerId: source == 'owner' ? ownerId : null,
                              totpCode: totpCtrl.text.trim(),
                            );
                        invalidateAllUnifiedProviders(ref.invalidate);
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setState(() {
                          saving = false;
                          error = e.toString();
                        });
                      }
                    },
              child: Text(saving ? 'Verifying...' : 'Verify & Mark Paid'),
            ),
          ],
        );
      },
    ),
  );
  totpCtrl.dispose();
  return ok ?? false;
}
