import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/ledger_models.dart';
import '../ledger_providers.dart';

Future<bool> showCreateExpenseDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool isManager,
  String? presetJobId,
  String? presetTreatment,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => _CreateExpenseDialog(
      ref: ref,
      isManager: isManager,
      presetJobId: presetJobId,
      presetTreatment: presetTreatment,
    ),
  );
  return res ?? false;
}

class _FunderRowDraft {
  _FunderRowDraft({
    required this.funderType,
    this.walletId,
    this.ownerId,
    String initialAmount = '',
  }) : amountCtrl = TextEditingController(text: initialAmount);

  String funderType; // 'wallet' | 'owner_out_of_pocket'
  String? walletId;
  String? ownerId;
  final TextEditingController amountCtrl;

  void dispose() => amountCtrl.dispose();
}

class _CreateExpenseDialog extends StatefulWidget {
  const _CreateExpenseDialog({
    required this.ref,
    required this.isManager,
    this.presetJobId,
    this.presetTreatment,
  });

  final WidgetRef ref;
  final bool isManager;
  final String? presetJobId;
  final String? presetTreatment;

  @override
  State<_CreateExpenseDialog> createState() => _CreateExpenseDialogState();
}

class _CreateExpenseDialogState extends State<_CreateExpenseDialog> {
  final _titleCtrl = TextEditingController();
  final _vendorCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _picker = ImagePicker();

  List<ExpenseSector> _sectors = const [];
  List<JobProfitSummary> _jobs = const [];
  List<WalletBalance> _wallets = const [];
  List<OwnerPosition> _owners = const [];

  String? _sectorId;
  String? _jobId;
  late String _treatment;
  DateTime _date = DateTime.now();
  final List<_FunderRowDraft> _funders = [];

  Uint8List? _receiptBytes;
  String? _receiptFileName;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _jobId = widget.presetJobId;
    _treatment = widget.isManager
        ? 'operating'
        : (widget.presetTreatment ?? 'operating');
    _loadLookups();
  }

  Future<void> _loadLookups() async {
    try {
      final repo = widget.ref.read(ledgerRepositoryProvider);
      final sectorsFuture = repo.fetchSectors();
      final jobsFuture = repo.fetchJobs();
      final walletsFuture = repo.fetchWallets();
      final ownersFuture = widget.isManager
          ? Future.value(const <OwnerPosition>[])
          : repo.fetchOwnerPositions();

      final results = await Future.wait([
        sectorsFuture,
        jobsFuture,
        walletsFuture,
        ownersFuture,
      ]);

      if (!mounted) return;
      final sectors = results[0] as List<ExpenseSector>;
      final jobs = results[1] as List<JobProfitSummary>;
      final wallets =
          (results[2] as List<WalletBalance>).where((w) => w.isActive).toList();
      final owners =
          (results[3] as List<OwnerPosition>).where((o) => o.status == 'active').toList();

      setState(() {
        _sectors = sectors;
        _jobs = jobs;
        _wallets = wallets;
        _owners = owners;
        _sectorId = sectors.isNotEmpty ? sectors.first.id : null;
        if (_funders.isEmpty && wallets.isNotEmpty) {
          _funders.add(
            _FunderRowDraft(
              funderType: 'wallet',
              walletId: wallets.first.walletId,
            ),
          );
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to load lookups: $e');
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _vendorCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    for (final f in _funders) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, maxWidth: 1600);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _receiptBytes = bytes;
        _receiptFileName = picked.name;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Image picker failed: $e');
    }
  }

  int _totalAmountPaisa() {
    try {
      return Money.parse(_amountCtrl.text).paisa;
    } catch (_) {
      return 0;
    }
  }

  int _funderSumPaisa() {
    var sum = 0;
    for (final f in _funders) {
      try {
        sum += Money.parse(f.amountCtrl.text).paisa;
      } catch (_) {}
    }
    return sum;
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Expense title / description is required.');
      return;
    }
    if (_sectorId == null) {
      setState(() => _error = 'Expense sector is required.');
      return;
    }
    final totalPaisa = _totalAmountPaisa();
    if (totalPaisa <= 0) {
      setState(() => _error = 'Expense amount must be positive.');
      return;
    }

    final funderInputs = <ExpenseFunderInput>[];
    var sumFunders = 0;
    for (final f in _funders) {
      int fPaisa;
      try {
        fPaisa = Money.parse(f.amountCtrl.text).paisa;
      } catch (_) {
        setState(() => _error = 'Every funder needs a valid monetary amount.');
        return;
      }
      if (fPaisa <= 0) {
        setState(() => _error = 'Every funder amount must be greater than zero.');
        return;
      }
      sumFunders += fPaisa;
      if (f.funderType == 'owner_out_of_pocket') {
        if (f.ownerId == null) {
          setState(() => _error = 'Select the funding Owner.');
          return;
        }
        funderInputs.add(
          ExpenseFunderInput.ownerOutOfPocket(
            ownerId: f.ownerId!,
            amountPaisa: fPaisa,
          ),
        );
      } else {
        if (f.walletId == null) {
          setState(() => _error = 'Select the funding Wallet.');
          return;
        }
        funderInputs.add(
          ExpenseFunderInput.wallet(walletId: f.walletId!, amountPaisa: fPaisa),
        );
      }
    }

    if (funderInputs.isEmpty || sumFunders != totalPaisa) {
      setState(
        () => _error =
            'Funder split sum (${Money(sumFunders).format()}) must exactly match expense amount (${Money(totalPaisa).format()}).',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      String? photoPath;
      if (_receiptBytes != null) {
        photoPath = await widget.ref
            .read(voucherStorageProvider)
            .uploadVoucherPhoto(
              rawBytes: _receiptBytes!,
              treatment: _treatment,
            );
      }

      final result = await widget.ref.read(ledgerRepositoryProvider).saveExpense(
            title: _titleCtrl.text.trim(),
            jobId: _jobId,
            sectorId: _sectorId!,
            vendorName: _vendorCtrl.text.trim().isEmpty ? null : _vendorCtrl.text.trim(),
            expenseDate: _date,
            treatment: _treatment,
            amountPaisa: totalPaisa,
            funders: funderInputs,
            voucherPhotoPath: photoPath,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      invalidateAllLedgerProviders(widget.ref.invalidate);
      if (!mounted) return;

      final status = result['status'] as String? ?? 'posted';
      if (status == 'pending_approval') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Voucher created above threshold -> Queued for Owner Approval.',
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
    final total = _totalAmountPaisa();
    final fundSum = _funderSumPaisa();
    final delta = total - fundSum;

    return AlertDialog(
      title: Text(
        widget.isManager
            ? 'New Operating Expense Voucher'
            : 'New Expense / Shared Investment Voucher',
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: SksColors.negativeBg,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: SksColors.negative),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: SksColors.negative, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!widget.isManager) ...[
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'operating',
                      label: Text('Operating Expense (P&L)'),
                    ),
                    ButtonSegment(
                      value: 'shared_investment',
                      label: Text('Shared Owner Investment (Equity Split)'),
                    ),
                  ],
                  selected: {_treatment},
                  onSelectionChanged: (s) {
                    setState(() {
                      _treatment = s.first;
                      // Update single funder row sensibly when amount entered
                      if (_funders.length == 1 && _funders.first.amountCtrl.text.isEmpty) {
                        _funders.first.amountCtrl.text = _amountCtrl.text;
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Voucher Title / Item *'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _sectorId,
                      decoration: const InputDecoration(labelText: 'Sector *'),
                      items: [
                        for (final s in _sectors)
                          DropdownMenuItem(
                            value: s.id,
                            child: Text('${s.nameEn} • ${s.nameBn}'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _sectorId = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _jobId,
                      decoration: const InputDecoration(labelText: 'Linked Job (Optional)'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Company Overhead / Non-Job'),
                        ),
                        for (final j in _jobs)
                          DropdownMenuItem<String?>(
                            value: j.jobId,
                            child: Text('${j.jobCode} • ${j.title}'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _jobId = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      onChanged: (val) {
                        setState(() {
                          if (_funders.length == 1) {
                            _funders.first.amountCtrl.text = val;
                          }
                        });
                      },
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Total Amount (৳) *'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _vendorCtrl,
                      decoration: const InputDecoration(labelText: 'Vendor / Contractor'),
                    ),
                  ),
                ],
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
                    labelText: 'Expense Date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                  ),
                  child: Text(
                    '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'FUNDING SOURCES (${Money(fundSum).format()} / ${Money(total).format()})',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: delta == 0 && total > 0
                              ? SksColors.positive
                              : SksColors.warning,
                        ),
                  ),
                  const Spacer(),
                  if (!widget.isManager || _wallets.length > 1)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _funders.add(
                            _FunderRowDraft(
                              funderType: 'wallet',
                              walletId:
                                  _wallets.isNotEmpty ? _wallets.first.walletId : null,
                              ownerId:
                                  _owners.isNotEmpty ? _owners.first.ownerId : null,
                            ),
                          );
                        });
                      },
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add Funder'),
                    ),
                ],
              ),
              for (var i = 0; i < _funders.length; i++) ...[
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (!widget.isManager && _owners.isNotEmpty) ...[
                      SizedBox(
                        width: 142,
                        child: DropdownButtonFormField<String>(
                          initialValue: _funders[i].funderType,
                          decoration: const InputDecoration(
                            labelText: 'Source Type',
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'wallet',
                              child: Text('Company Wallet'),
                            ),
                            DropdownMenuItem(
                              value: 'owner_out_of_pocket',
                              child: Text('Owner Pocket'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              _funders[i].funderType = v;
                              if (v == 'owner_out_of_pocket' &&
                                  _funders[i].ownerId == null &&
                                  _owners.isNotEmpty) {
                                _funders[i].ownerId = _owners.first.ownerId;
                              }
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      flex: 2,
                      child: _funders[i].funderType == 'owner_out_of_pocket'
                          ? DropdownButtonFormField<String>(
                              initialValue: _funders[i].ownerId,
                              decoration: const InputDecoration(
                                labelText: 'Owner *',
                                isDense: true,
                              ),
                              items: [
                                for (final o in _owners)
                                  DropdownMenuItem(
                                    value: o.ownerId,
                                    child: Text(o.fullName),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _funders[i].ownerId = v),
                            )
                          : DropdownButtonFormField<String>(
                              initialValue: _funders[i].walletId,
                              decoration: const InputDecoration(
                                labelText: 'Wallet *',
                                isDense: true,
                              ),
                              items: [
                                for (final w in _wallets)
                                  DropdownMenuItem(
                                    value: w.walletId,
                                    child: Text('${w.name} (${w.balance.format()})'),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _funders[i].walletId = v),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _funders[i].amountCtrl,
                        onChanged: (_) => setState(() {}),
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: '৳ Share',
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_funders.length > 1)
                      IconButton(
                        onPressed: () {
                          setState(() {
                            final removed = _funders.removeAt(i);
                            removed.dispose();
                          });
                        },
                        icon: const Icon(Icons.close, size: 18),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 16),
                    label: Text(
                      _receiptFileName == null
                          ? 'Attach Receipt Photo'
                          : 'Change ($_receiptFileName)',
                    ),
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 16),
                      label: const Text('Camera'),
                    ),
                  ],
                  if (_receiptBytes != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Remove Photo',
                      onPressed: () => setState(() {
                        _receiptBytes = null;
                        _receiptFileName = null;
                      }),
                      icon: const Icon(Icons.delete_outline, size: 18),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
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
          child: Text(_saving ? 'Posting Voucher...' : 'Post Voucher'),
        ),
      ],
    );
  }
}

Future<void> showVoucherPhotoDialog(
  BuildContext context,
  WidgetRef ref, {
  required String voucherNo,
  required String storagePath,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _VoucherPhotoDialog(
      ref: ref,
      voucherNo: voucherNo,
      storagePath: storagePath,
    ),
  );
}

class _VoucherPhotoDialog extends StatelessWidget {
  const _VoucherPhotoDialog({
    required this.ref,
    required this.voucherNo,
    required this.storagePath,
  });

  final WidgetRef ref;
  final String voucherNo;
  final String storagePath;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Voucher Receipt • $voucherNo'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: FutureBuilder<String>(
          future: ref.read(voucherStorageProvider).getSignedVoucherUrl(storagePath),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError || !snap.hasData) {
              return Center(
                child: Text(
                  'Unable to load receipt image: ${snap.error}',
                  style: const TextStyle(color: SksColors.negative),
                ),
              );
            }
            return InteractiveViewer(
              child: Image.network(snap.data!, fit: BoxFit.contain),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
