import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../ledger/domain/ledger_models.dart';
import '../../../ledger/presentation/ledger_providers.dart';
import '../../../ledger/presentation/widgets/attribution_chip.dart';
import '../../../notifications/presentation/notification_providers.dart';
import '../../domain/workforce_models.dart';
import '../workforce_providers.dart';

Future<bool> showSetSalaryRateDialog(
  BuildContext context,
  WidgetRef ref, {
  required StaffFinancialSummary person,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _SetSalaryRateDialog(ref: ref, person: person),
  );
  return res ?? false;
}

class _SetSalaryRateDialog extends StatefulWidget {
  const _SetSalaryRateDialog({required this.ref, required this.person});
  final WidgetRef ref;
  final StaffFinancialSummary person;

  @override
  State<_SetSalaryRateDialog> createState() => _SetSalaryRateDialogState();
}

class _SetSalaryRateDialogState extends State<_SetSalaryRateDialog> {
  late final TextEditingController _rateCtrl;
  final _reasonCtrl = TextEditingController();
  DateTime _effectiveFrom = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _rateCtrl = TextEditingController(
      text: (widget.person.currentMonthlyRatePaisa / 100).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    int ratePaisa;
    try {
      ratePaisa = Money.parse(_rateCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid monthly salary rate.');
      return;
    }
    if (ratePaisa < 0) {
      setState(() => _error = 'Monthly rate cannot be negative.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(workforceRepositoryProvider).setSalaryRate(
            profileId: widget.person.profileId,
            effectiveFrom: _effectiveFrom,
            monthlyRatePaisa: ratePaisa,
            reason: _reasonCtrl.text.trim().isEmpty ? null : _reasonCtrl.text.trim(),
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
      title: Text('Update Monthly Salary • ${widget.person.fullName}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              _DialogError(message: _error!),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _rateCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Monthly Salary Rate (৳ BDT) *',
              ),
            ),
            const SizedBox(height: 10),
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
                child: Text(_fmtDate(_effectiveFrom)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _reasonCtrl,
              decoration: const InputDecoration(labelText: 'Increment / Revision Note'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Save Rate'),
        ),
      ],
    );
  }
}

Future<bool> showRunPayrollDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<StaffFinancialSummary> staffList,
  StaffFinancialSummary? initialPerson,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _RunPayrollDialog(
      ref: ref,
      staffList: staffList.where((s) => s.status == 'active').toList(),
      initialPerson: initialPerson,
    ),
  );
  return res ?? false;
}

class _RunPayrollDialog extends StatefulWidget {
  const _RunPayrollDialog({
    required this.ref,
    required this.staffList,
    this.initialPerson,
  });

  final WidgetRef ref;
  final List<StaffFinancialSummary> staffList;
  final StaffFinancialSummary? initialPerson;

  @override
  State<_RunPayrollDialog> createState() => _RunPayrollDialogState();
}

class _RunPayrollDialogState extends State<_RunPayrollDialog> {
  final _workedDaysCtrl = TextEditingController();
  final _bonusCtrl = TextEditingController(text: '0.00');
  final _adjCtrl = TextEditingController(text: '0.00');
  final _notesCtrl = TextEditingController();

  String? _personId;
  late DateTime _month;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    _personId = widget.initialPerson?.profileId ??
        (widget.staffList.isNotEmpty ? widget.staffList.first.profileId : null);
    _workedDaysCtrl.text = calendarDaysForMonth(_month).toString();
  }

  @override
  void dispose() {
    _workedDaysCtrl.dispose();
    _bonusCtrl.dispose();
    _adjCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_personId == null) {
      setState(() => _error = 'Select a staff member or manager.');
      return;
    }
    final calDays = calendarDaysForMonth(_month);
    final worked = int.tryParse(_workedDaysCtrl.text.trim());
    if (worked == null || worked < 0 || worked > calDays) {
      setState(() => _error = 'Worked days must be between 0 and $calDays.');
      return;
    }
    int bonus;
    int adj;
    try {
      bonus = Money.parse(_bonusCtrl.text).paisa;
      adj = Money.parse(_adjCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter valid bonus/adjustment monetary values.');
      return;
    }
    if (bonus < 0) {
      setState(() => _error = 'Bonus cannot be negative.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ref.read(workforceRepositoryProvider).runPayroll(
            personId: _personId!,
            payrollMonth: _month,
            workedDays: worked,
            bonusPaisa: bonus,
            manualAdjustmentPaisa: adj,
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
    final person = widget.staffList.where((s) => s.profileId == _personId).firstOrNull;
    final calDays = calendarDaysForMonth(_month);
    final worked = (int.tryParse(_workedDaysCtrl.text.trim()) ?? calDays).clamp(0, calDays);
    final rate = person?.currentMonthlyRatePaisa ?? 0;
    final prorated = computeProratedSalaryPaisa(
      monthlyRatePaisa: rate,
      calendarDaysInMonth: calDays,
      workedDays: worked,
    );
    final bonus = _safeMoney(_bonusCtrl.text).paisa;
    final adj = _safeMoney(_adjCtrl.text).paisa;
    final gross = math.max(0, prorated + bonus + adj);

    return AlertDialog(
      title: const Text('Run Monthly Payroll (Prorated)'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _DialogError(message: _error!),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _personId,
                decoration: const InputDecoration(labelText: 'Employee / Manager *'),
                items: [
                  for (final s in widget.staffList)
                    DropdownMenuItem(
                      value: s.profileId,
                      child: Text(
                        '${s.fullName} (${s.staffCode} • Rate ${s.currentMonthlyRate.format()})',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _personId = v),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _month,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() {
                            _month = DateTime(picked.year, picked.month, 1);
                            _workedDaysCtrl.text =
                                calendarDaysForMonth(_month).toString();
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Payroll Month',
                          suffixIcon: Icon(Icons.calendar_month_outlined, size: 16),
                        ),
                        child: Text(
                          '${_month.year}-${_month.month.toString().padLeft(2, '0')}',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _workedDaysCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Worked Days (of $calDays)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _bonusCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Bonus (৳)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _adjCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Adjustment (+/- ৳)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: SksColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                  border: Border.all(color: SksColors.border),
                ),
                child: Column(
                  children: [
                    _PreviewRow('Base Monthly Rate', Money(rate).format()),
                    _PreviewRow(
                      'Prorated ($worked / $calDays days)',
                      Money(prorated).format(),
                    ),
                    _PreviewRow('Bonus', Money(bonus).format()),
                    _PreviewRow('Manual Adjustment', Money(adj).format(showPlusSign: true)),
                    const Divider(height: 12),
                    _PreviewRow(
                      'Gross Payroll Accrued',
                      Money(gross).format(),
                      bold: true,
                    ),
                  ],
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
          child: Text(_saving ? 'Posting...' : 'Post Payroll Accrual'),
        ),
      ],
    );
  }
}

Future<bool> showGiveAdvanceDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<StaffFinancialSummary> staffList,
  required List<WalletBalance> wallets,
  required String currentUserId,
  StaffFinancialSummary? initialPerson,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _GiveAdvanceDialog(
      ref: ref,
      staffList: staffList
          .where((s) => s.status == 'active' && s.profileId != currentUserId)
          .toList(),
      wallets: wallets.where((w) => w.isActive).toList(),
      initialPerson: initialPerson,
    ),
  );
  return res ?? false;
}

class _GiveAdvanceDialog extends StatefulWidget {
  const _GiveAdvanceDialog({
    required this.ref,
    required this.staffList,
    required this.wallets,
    this.initialPerson,
  });

  final WidgetRef ref;
  final List<StaffFinancialSummary> staffList;
  final List<WalletBalance> wallets;
  final StaffFinancialSummary? initialPerson;

  @override
  State<_GiveAdvanceDialog> createState() => _GiveAdvanceDialogState();
}

class _GiveAdvanceDialogState extends State<_GiveAdvanceDialog> {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _personId;
  String? _walletId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _personId = widget.initialPerson != null &&
            widget.staffList.any((s) => s.profileId == widget.initialPerson!.profileId)
        ? widget.initialPerson!.profileId
        : (widget.staffList.isNotEmpty ? widget.staffList.first.profileId : null);
    _walletId = widget.wallets.isNotEmpty ? widget.wallets.first.walletId : null;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_personId == null || _walletId == null) {
      setState(() => _error = 'Select both recipient and source wallet.');
      return;
    }
    int paisa;
    try {
      paisa = Money.parse(_amountCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid advance amount.');
      return;
    }
    if (paisa <= 0) {
      setState(() => _error = 'Advance amount must be positive.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await widget.ref.read(workforceRepositoryProvider).giveAdvance(
            personId: _personId!,
            walletId: _walletId!,
            advanceDate: _date,
            amountPaisa: paisa,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (!mounted) return;
      if (res['status'] == 'pending_approval') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Advance exceeds threshold -> Queued for Owner approval.'),
          ),
        );
      }
      Navigator.of(context).pop(true);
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
      title: const Text('Issue Staff / Manager Advance'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _DialogError(message: _error!),
                const SizedBox(height: 10),
              ],
              if (widget.staffList.isEmpty)
                const Text('No eligible recipients available (self-advance is forbidden).')
              else ...[
                DropdownButtonFormField<String>(
                  initialValue: _personId,
                  decoration: const InputDecoration(labelText: 'Recipient *'),
                  items: [
                    for (final s in widget.staffList)
                      DropdownMenuItem(
                        value: s.profileId,
                        child: Text(
                          '${s.fullName} (Adv: ${s.remainingAdvance.format()})',
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _personId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _walletId,
                  decoration: const InputDecoration(labelText: 'Pay From Wallet *'),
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
                  decoration: const InputDecoration(labelText: 'Advance Amount (৳) *'),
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
                      labelText: 'Advance Date',
                      suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                    ),
                    child: Text(_fmtDate(_date)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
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
        if (widget.staffList.isNotEmpty)
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: Text(_saving ? 'Issuing...' : 'Issue Advance'),
          ),
      ],
    );
  }
}

Future<bool> showExecutePayoutDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<StaffFinancialSummary> staffList,
  required List<WalletBalance> wallets,
  required String currentUserId,
  StaffFinancialSummary? initialPerson,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _ExecutePayoutDialog(
      ref: ref,
      staffList: staffList
          .where((s) => s.status == 'active' && s.profileId != currentUserId)
          .toList(),
      wallets: wallets.where((w) => w.isActive).toList(),
      initialPerson: initialPerson,
    ),
  );
  return res ?? false;
}

class _ExecutePayoutDialog extends StatefulWidget {
  const _ExecutePayoutDialog({
    required this.ref,
    required this.staffList,
    required this.wallets,
    this.initialPerson,
  });

  final WidgetRef ref;
  final List<StaffFinancialSummary> staffList;
  final List<WalletBalance> wallets;
  final StaffFinancialSummary? initialPerson;

  @override
  State<_ExecutePayoutDialog> createState() => _ExecutePayoutDialogState();
}

class _ExecutePayoutDialogState extends State<_ExecutePayoutDialog> {
  final _grossCtrl = TextEditingController();
  final _recoveryCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _personId;
  String? _walletId;
  String _kind = 'salary';
  String _channel = 'Cash';
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _personId = widget.initialPerson != null &&
            widget.staffList.any((s) => s.profileId == widget.initialPerson!.profileId)
        ? widget.initialPerson!.profileId
        : (widget.staffList.isNotEmpty ? widget.staffList.first.profileId : null);
    _walletId = widget.wallets.isNotEmpty ? widget.wallets.first.walletId : null;
    _prefillForPerson();
  }

  void _prefillForPerson() {
    final s = widget.staffList.where((e) => e.profileId == _personId).firstOrNull;
    if (s == null) return;
    final gross = math.max(0, s.payablePaisa);
    final maxRec = math.min(gross, math.max(0, s.remainingAdvancePaisa));
    _grossCtrl.text = (gross / 100).toStringAsFixed(2);
    _recoveryCtrl.text = (maxRec / 100).toStringAsFixed(2);
  }

  @override
  void dispose() {
    _grossCtrl.dispose();
    _recoveryCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_personId == null) {
      setState(() => _error = 'Select recipient.');
      return;
    }
    int gross;
    int recovery;
    try {
      gross = Money.parse(_grossCtrl.text).paisa;
      recovery = Money.parse(_recoveryCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter valid gross and recovery amounts.');
      return;
    }
    if (gross <= 0) {
      setState(() => _error = 'Gross payout must be positive.');
      return;
    }
    if (recovery < 0 || recovery > gross) {
      setState(() => _error = 'Advance recovery must be between 0 and gross settled.');
      return;
    }
    final cashPaid = gross - recovery;
    if (cashPaid > 0 && _walletId == null) {
      setState(() => _error = 'Select a wallet when net cash payout > 0.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await widget.ref.read(workforceRepositoryProvider).executePayout(
            personId: _personId!,
            walletId: cashPaid > 0 ? _walletId : null,
            payoutDate: _date,
            payoutKind: _kind,
            grossSettledPaisa: gross,
            advanceRecoveredPaisa: recovery,
            channel: _channel,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (!mounted) return;
      final status = res['status'] as String? ?? 'posted';
      final payoutNo = res['payout_no'] as String? ?? '';
      if (status == 'posted') {
        final targetPerson =
            widget.staffList.where((e) => e.profileId == _personId).firstOrNull;
        Future.microtask(() async {
          try {
            if (targetPerson != null) {
              final po = PayoutRecord.fromJson(res);
              await widget.ref.read(payslipPdfServiceProvider).archivePayslipToStorage(
                    payout: po,
                    recipientName: targetPerson.fullName,
                    recipientStaffCode: targetPerson.staffCode,
                    designation: targetPerson.designation,
                  );
            }
          } catch (_) {}
          try {
            await widget.ref.read(notificationRepositoryProvider).dispatchDeliveries();
          } catch (_) {}
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'pending_approval'
                ? 'Payout $payoutNo queued for Owner Approval.'
                : 'Payout $payoutNo posted & email/push notifications queued.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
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
    final s = widget.staffList.where((e) => e.profileId == _personId).firstOrNull;
    final gross = _safeMoney(_grossCtrl.text).paisa;
    final recovery = _safeMoney(_recoveryCtrl.text).paisa;
    final cashOut = math.max(0, gross - recovery);

    return AlertDialog(
      title: const Text('Execute Salary / Job Bill Payout'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _DialogError(message: _error!),
                const SizedBox(height: 10),
              ],
              if (widget.staffList.isEmpty)
                const Text('No eligible recipients available (self-payout is forbidden).')
              else ...[
                DropdownButtonFormField<String>(
                  initialValue: _personId,
                  decoration: const InputDecoration(labelText: 'Recipient *'),
                  items: [
                    for (final item in widget.staffList)
                      DropdownMenuItem(
                        value: item.profileId,
                        child: Text(
                          '${item.fullName} (Payable ${item.payable.format()})',
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _personId = v;
                      _prefillForPerson();
                    });
                  },
                ),
                if (s != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: SksColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                      border: Border.all(color: SksColors.border),
                    ),
                    child: Column(
                      children: [
                        _PreviewRow('Payable Balance', s.payable.format()),
                        _PreviewRow('Outstanding Advance', s.remainingAdvance.format()),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _kind,
                        decoration: const InputDecoration(labelText: 'Payout Kind'),
                        items: const [
                          DropdownMenuItem(value: 'salary', child: Text('Salary')),
                          DropdownMenuItem(value: 'job_bill', child: Text('Job Bill')),
                          DropdownMenuItem(value: 'bonus', child: Text('Bonus')),
                          DropdownMenuItem(value: 'mixed', child: Text('Mixed Settlement')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _kind = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _channel,
                        decoration: const InputDecoration(labelText: 'Channel'),
                        items: const [
                          DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                          DropdownMenuItem(value: 'Bank', child: Text('Bank')),
                          DropdownMenuItem(value: 'bKash', child: Text('bKash')),
                          DropdownMenuItem(value: 'Nagad', child: Text('Nagad')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _channel = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _grossCtrl,
                        onChanged: (_) => setState(() {}),
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Gross Settled (৳) *'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _recoveryCtrl,
                        onChanged: (_) => setState(() {}),
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Advance Recovered (৳)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (cashOut > 0)
                  DropdownButtonFormField<String>(
                    initialValue: _walletId,
                    decoration: InputDecoration(
                      labelText: 'Source Wallet (Net Cash Out: ${Money(cashOut).format()}) *',
                    ),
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
                      labelText: 'Payout Date',
                      suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                    ),
                    child: Text(_fmtDate(_date)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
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
        if (widget.staffList.isNotEmpty)
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: Text(_saving ? 'Processing...' : 'Execute Payout'),
          ),
      ],
    );
  }
}

Future<bool> showRecordDrawingDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<OwnerPosition> owners,
  required List<WalletBalance> wallets,
  required String currentUserId,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _RecordDrawingDialog(
      ref: ref,
      owners: owners.where((o) => o.status == 'active').toList(),
      wallets: wallets.where((w) => w.isActive).toList(),
      currentUserId: currentUserId,
    ),
  );
  return res ?? false;
}

class _RecordDrawingDialog extends StatefulWidget {
  const _RecordDrawingDialog({
    required this.ref,
    required this.owners,
    required this.wallets,
    required this.currentUserId,
  });

  final WidgetRef ref;
  final List<OwnerPosition> owners;
  final List<WalletBalance> wallets;
  final String currentUserId;

  @override
  State<_RecordDrawingDialog> createState() => _RecordDrawingDialogState();
}

class _RecordDrawingDialogState extends State<_RecordDrawingDialog> {
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _ownerId;
  String? _walletId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ownerId = widget.owners.isNotEmpty ? widget.owners.first.ownerId : null;
    _walletId = widget.wallets.isNotEmpty ? widget.wallets.first.walletId : null;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_ownerId == null || _walletId == null) {
      setState(() => _error = 'Select owner and wallet.');
      return;
    }
    int paisa;
    try {
      paisa = Money.parse(_amountCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid drawing amount.');
      return;
    }
    if (paisa <= 0) {
      setState(() => _error = 'Drawing amount must be positive.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await widget.ref.read(workforceRepositoryProvider).recordDrawing(
            ownerId: _ownerId!,
            walletId: _walletId!,
            txDate: _date,
            amountPaisa: paisa,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (!mounted) return;
      if (res['status'] == 'pending_approval') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Drawing requires co-owner / Admin approval -> Queued in Approval Inbox.',
            ),
          ),
        );
      }
      Navigator.of(context).pop(true);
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
    final owner = widget.owners.where((o) => o.ownerId == _ownerId).firstOrNull;
    final entered = _safeMoney(_amountCtrl.text).paisa;
    final needsCoOwner = _ownerId == widget.currentUserId ||
        (owner != null && entered > owner.companyAccountBPaisa);

    return AlertDialog(
      title: const Text('Record Owner Drawing'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _DialogError(message: _error!),
                const SizedBox(height: 10),
              ],
              DropdownButtonFormField<String>(
                initialValue: _ownerId,
                decoration: const InputDecoration(labelText: 'Drawing Owner *'),
                items: [
                  for (final o in widget.owners)
                    DropdownMenuItem(
                      value: o.ownerId,
                      child: Text(
                        '${o.fullName} (Account B: ${o.b.format(showPlusSign: true)})',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _ownerId = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _walletId,
                decoration: const InputDecoration(labelText: 'Withdraw From Wallet *'),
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
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Drawing Amount (৳) *'),
              ),
              if (needsCoOwner) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: SksColors.warningBg,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: SksColors.warning),
                  ),
                  child: const Text(
                    'Self-drawings, drawings exceeding Account B, or >= threshold automatically require Co-Owner / Admin approval.',
                    style: TextStyle(color: SksColors.warning, fontSize: 12),
                  ),
                ),
              ],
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
                    labelText: 'Drawing Date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                  ),
                  child: Text(_fmtDate(_date)),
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
          child: Text(_saving ? 'Submitting...' : 'Submit Drawing'),
        ),
      ],
    );
  }
}

Future<void> showStaffProfileSheet(
  BuildContext context,
  WidgetRef ref, {
  required StaffFinancialSummary summary,
  required List<WalletBalance> wallets,
  required String currentUserId,
  required bool isManager,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollCtrl) => _StaffProfileSheetBody(
        summary: summary,
        wallets: wallets,
        currentUserId: currentUserId,
        isManager: isManager,
        scrollController: scrollCtrl,
      ),
    ),
  );
}

class _StaffProfileSheetBody extends ConsumerStatefulWidget {
  const _StaffProfileSheetBody({
    required this.summary,
    required this.wallets,
    required this.currentUserId,
    required this.isManager,
    required this.scrollController,
  });

  final StaffFinancialSummary summary;
  final List<WalletBalance> wallets;
  final String currentUserId;
  final bool isManager;
  final ScrollController scrollController;

  @override
  ConsumerState<_StaffProfileSheetBody> createState() =>
      _StaffProfileSheetBodyState();
}

class _StaffProfileSheetBodyState
    extends ConsumerState<_StaffProfileSheetBody> {
  int _tabIdx = 0;

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final accruals = ref
            .watch(payrollAccrualsProvider(s.profileId))
            .asData
            ?.value ??
        const <PayrollAccrualRecord>[];
    final payouts =
        ref.watch(payoutsProvider(s.profileId)).asData?.value ?? const <PayoutRecord>[];
    final advances =
        ref.watch(advancesProvider(s.profileId)).asData?.value ?? const <AdvanceRecord>[];
    final entries = ref
            .watch(
              partyEntriesProvider((personId: s.profileId, ledgerBook: null)),
            )
            .asData
            ?.value ??
        const <PartyEntryRecord>[];

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.fullName} (${s.staffCode})',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    '${s.designation ?? s.role.toUpperCase()} • Present Rate ${s.currentMonthlyRate.format()}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            StatusBadge(status: s.status),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _MiniStat('Present Salary', s.currentMonthlyRate.format()),
            _MiniStat('Pending Salary', s.payable.format()),
            _MiniStat('Paid Total', s.totalPaid.format()),
            _MiniStat(
              'Last Salary Paid',
              s.lastSalaryCash != null
                  ? '${s.lastSalaryCash!.format()} (${s.lastSalaryDate ?? ''})'
                  : 'None yet',
            ),
            _MiniStat('Total Earned', s.totalEarned.format()),
            _MiniStat('Remaining Advance', s.remainingAdvance.format()),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!widget.isManager ||
                (s.role == 'staff' && s.profileId != widget.currentUserId)) ...[
              OutlinedButton.icon(
                onPressed: () => showSetSalaryRateDialog(
                  context,
                  ref,
                  person: s,
                ),
                icon: const Icon(Icons.edit_note, size: 16),
                label: const Text('Set Salary Rate'),
              ),
              FilledButton.icon(
                onPressed: () => showRunPayrollDialog(
                  context,
                  ref,
                  staffList: [s],
                  initialPerson: s,
                ),
                icon: const Icon(Icons.calendar_month_outlined, size: 16),
                label: const Text('Run Payroll'),
              ),
            ],
            if (s.profileId != widget.currentUserId) ...[
              OutlinedButton.icon(
                onPressed: () => showGiveAdvanceDialog(
                  context,
                  ref,
                  staffList: [s],
                  wallets: widget.wallets,
                  currentUserId: widget.currentUserId,
                  initialPerson: s,
                ),
                icon: const Icon(Icons.fast_forward_outlined, size: 16),
                label: const Text('Give Advance'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: SksColors.brass),
                onPressed: s.payablePaisa <= 0
                    ? null
                    : () => showExecutePayoutDialog(
                          context,
                          ref,
                          staffList: [s],
                          wallets: widget.wallets,
                          currentUserId: widget.currentUserId,
                          initialPerson: s,
                        ),
                icon: const Icon(Icons.payments_outlined, size: 16),
                label: const Text('Execute Payout'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        SegmentedButton<int>(
          segments: [
            ButtonSegment(value: 0, label: Text('Payouts (${payouts.length})')),
            ButtonSegment(value: 1, label: Text('Payroll (${accruals.length})')),
            ButtonSegment(value: 2, label: Text('Advances (${advances.length})')),
            ButtonSegment(value: 3, label: Text('Ledger (${entries.length})')),
          ],
          selected: {_tabIdx},
          onSelectionChanged: (sel) => setState(() => _tabIdx = sel.first),
        ),
        const SizedBox(height: 12),
        if (_tabIdx == 0)
          for (final p in payouts)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text('${p.payoutNo} • ${p.payoutKind} (${p.channel})'),
                subtitle: Text(
                  '${p.payoutDate} • Gross ${p.grossSettled.format()} − Adv ${p.advanceRecovered.format()}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          p.cashPaid.format(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        StatusBadge(status: p.status),
                      ],
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Download PDF Payslip',
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      onPressed: () => ref
                          .read(payslipPdfServiceProvider)
                          .shareOrDownloadPayslip(
                            payout: p,
                            recipientName: s.fullName,
                            recipientStaffCode: s.staffCode,
                            designation: s.designation,
                          ),
                    ),
                  ],
                ),
              ),
            )
        else if (_tabIdx == 1)
          for (final a in accruals)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  '${a.payrollMonth} • ${a.workedDays}/${a.calendarDaysInMonth} days',
                ),
                subtitle: Text(
                  'Prorated ${Money(a.proratedSalaryPaisa).format()} + Bonus ${Money(a.bonusPaisa).format()}',
                ),
                trailing: Text(
                  a.grossAccrued.format(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            )
        else if (_tabIdx == 2)
          for (final adv in advances)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text('${adv.advanceDate} • ${adv.notes ?? 'Advance'}'),
                subtitle: StatusBadge(status: adv.status),
                trailing: Text(
                  adv.amount.format(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            )
        else
          for (final e in entries)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                title: Text(e.description),
                subtitle: Text('${e.entryDate} • ${e.ledgerBook}'),
                trailing: Text(
                  e.amount.format(showPlusSign: true),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: e.amountPaisa >= 0
                        ? SksColors.positive
                        : SksColors.negative,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: SksColors.surfaceAlt,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: SksColors.border),
      ),
      child: Column(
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
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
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
      ),
    );
  }
}

class _DialogError extends StatelessWidget {
  const _DialogError({required this.message});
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

Money _safeMoney(String raw) {
  try {
    return Money.parse(raw);
  } catch (_) {
    return Money.zero;
  }
}

String _fmtDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
