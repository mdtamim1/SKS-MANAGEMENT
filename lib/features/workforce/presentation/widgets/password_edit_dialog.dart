import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../ledger/domain/ledger_models.dart';
import '../../../ledger/presentation/ledger_providers.dart';
import '../workforce_providers.dart';

String _formatFnError(Object error) {
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map && details['error'] != null) {
      return details['error'].toString();
    }
    return error.reasonPhrase ?? error.toString();
  }
  return error.toString();
}

Future<bool> showPasswordEditJobDialog(
  BuildContext context,
  WidgetRef ref, {
  required JobProfitSummary job,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _PasswordEditJobDialog(ref: ref, job: job),
  );
  return res ?? false;
}

class _PasswordEditJobDialog extends StatefulWidget {
  const _PasswordEditJobDialog({required this.ref, required this.job});
  final WidgetRef ref;
  final JobProfitSummary job;

  @override
  State<_PasswordEditJobDialog> createState() => _PasswordEditJobDialogState();
}

class _PasswordEditJobDialogState extends State<_PasswordEditJobDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _revenueCtrl;
  late final TextEditingController _notesCtrl;
  final _reasonCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  late String _status;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.job.title);
    _revenueCtrl = TextEditingController(
      text: (widget.job.agreedRevenuePaisa / 100).toStringAsFixed(2),
    );
    _notesCtrl = TextEditingController();
    _status = widget.job.status;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _revenueCtrl.dispose();
    _notesCtrl.dispose();
    _reasonCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    final reason = _reasonCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (title.isEmpty) {
      setState(() => _error = 'Job title cannot be empty.');
      return;
    }
    int revPaisa;
    try {
      revPaisa = Money.parse(_revenueCtrl.text).paisa;
    } catch (_) {
      setState(() => _error = 'Enter a valid agreed revenue amount.');
      return;
    }
    if (revPaisa < 0) {
      setState(() => _error = 'Revenue cannot be negative.');
      return;
    }
    if (reason.length < 10) {
      setState(() => _error = 'Audit edit reason must be at least 10 characters.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = 'Enter your current account password to unlock this edit.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final payload = <String, dynamic>{
        'title': title,
        'agreed_revenue_paisa': revPaisa,
        'status': _status,
        if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      };

      await widget.ref.read(workforceRepositoryProvider).verifyPasswordAndApplyEdit(
            password: password,
            targetTable: 'jobs',
            targetId: widget.job.jobId,
            payload: payload,
            reason: reason,
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _formatFnError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Password-Protected Edit • ${widget.job.jobCode}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SecurityBanner(
                text:
                    'Version v${widget.job.version} • Financial edits require password re-verification, >=10 char reason, and write an immutable audit diff.',
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                _ErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Job Title *'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _revenueCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Agreed Revenue (৳) *'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(value: 'open', child: Text('Open')),
                        DropdownMenuItem(
                          value: 'partially_paid',
                          child: Text('Partially Paid'),
                        ),
                        DropdownMenuItem(value: 'settled', child: Text('Settled')),
                        DropdownMenuItem(value: 'voided', child: Text('Voided')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _status = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Updated Notes (Optional)'),
              ),
              const Divider(height: 22),
              TextField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Mandatory Audit Reason (>= 10 characters) *',
                  hintText: 'e.g., Client revised scope rate per signed addendum',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm Account Password *',
                  prefixIcon: Icon(Icons.lock_outline, size: 18),
                ),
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
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.verified_user_outlined, size: 16),
          label: Text(_saving ? 'Verifying...' : 'Verify & Apply Edit'),
        ),
      ],
    );
  }
}

Future<bool> showPasswordEditExpenseDialog(
  BuildContext context,
  WidgetRef ref, {
  required ExpenseRecord expense,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _PasswordEditExpenseDialog(ref: ref, expense: expense),
  );
  return res ?? false;
}

class _PasswordEditExpenseDialog extends StatefulWidget {
  const _PasswordEditExpenseDialog({required this.ref, required this.expense});
  final WidgetRef ref;
  final ExpenseRecord expense;

  @override
  State<_PasswordEditExpenseDialog> createState() =>
      _PasswordEditExpenseDialogState();
}

class _PasswordEditExpenseDialogState extends State<_PasswordEditExpenseDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _vendorCtrl;
  late final TextEditingController _notesCtrl;
  final _reasonCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _voidVoucher = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.expense.title);
    _vendorCtrl = TextEditingController(text: widget.expense.vendorName ?? '');
    _notesCtrl = TextEditingController(text: widget.expense.notes ?? '');
    _voidVoucher = widget.expense.status == 'voided';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _vendorCtrl.dispose();
    _notesCtrl.dispose();
    _reasonCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    final reason = _reasonCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (title.isEmpty) {
      setState(() => _error = 'Voucher title cannot be empty.');
      return;
    }
    if (reason.length < 10) {
      setState(() => _error = 'Audit reason must be at least 10 characters.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = 'Enter your current account password.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final payload = <String, dynamic>{
        'title': title,
        'vendor_name': _vendorCtrl.text.trim(),
        'notes': _notesCtrl.text.trim(),
        if (_voidVoucher && widget.expense.status != 'voided') 'status': 'voided',
      };

      await widget.ref.read(workforceRepositoryProvider).verifyPasswordAndApplyEdit(
            password: password,
            targetTable: 'expenses',
            targetId: widget.expense.id,
            payload: payload,
            reason: reason,
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _formatFnError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Password-Protected Edit • ${widget.expense.voucherNo}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SecurityBanner(
                text:
                    'Version v${widget.expense.version} • Monetary amounts remain immutable; voiding posts atomic reversal entries across wallets and partner books.',
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                _ErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Voucher Title *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _vendorCtrl,
                decoration: const InputDecoration(labelText: 'Vendor / Contractor'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              if (widget.expense.status == 'posted') ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _voidVoucher,
                  onChanged: (v) => setState(() => _voidVoucher = v),
                  title: const Text(
                    'Void this voucher & reverse wallet/partner postings',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              const Divider(height: 20),
              TextField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Mandatory Audit Reason (>= 10 characters) *',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm Account Password *',
                  prefixIcon: Icon(Icons.lock_outline, size: 18),
                ),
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
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.verified_user_outlined, size: 16),
          label: Text(_saving ? 'Verifying...' : 'Verify & Apply Edit'),
        ),
      ],
    );
  }
}

class _SecurityBanner extends StatelessWidget {
  const _SecurityBanner({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: SksColors.warningBg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: SksColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.shield_outlined, size: 16, color: SksColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: SksColors.warning, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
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
