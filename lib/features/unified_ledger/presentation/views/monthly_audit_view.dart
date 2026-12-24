import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../ledger/data/csv_export_stub.dart'
    if (dart.library.js_interop) '../../../ledger/data/csv_export_web.dart';
import '../../data/monthly_audit_pdf_service.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';

class MonthlyAuditView extends ConsumerStatefulWidget {
  const MonthlyAuditView({super.key});

  @override
  ConsumerState<MonthlyAuditView> createState() => _MonthlyAuditViewState();
}

class _MonthlyAuditViewState extends ConsumerState<MonthlyAuditView> {
  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  final _pdfService = MonthlyAuditPdfService();
  bool _printing = false;
  bool _backingUp = false;

  Future<void> _exportFullJsonBackup() async {
    setState(() => _backingUp = true);
    try {
      final snapshot =
          await ref.read(unifiedRepositoryProvider).exportFullBackup();
      final pretty = const JsonEncoder.withIndent('  ').convert(snapshot);
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final filename = 'SKS_Full_Backup_$stamp.json';
      final downloaded = await downloadJsonFile(filename, pretty);
      final counts = Map<String, dynamic>.from(
        (snapshot['counts'] as Map?) ?? const {},
      );
      final summary =
          'Owners: ${counts['ledger_owners'] ?? 0}, Staff/Mgr: ${counts['ledger_staff'] ?? 0}, Works: ${counts['ledger_works'] ?? 0}, Txns: ${(counts['ledger_owner_txns'] ?? 0) + (counts['ledger_staff_txns'] ?? 0) + (counts['ledger_work_txns'] ?? 0) + (counts['ledger_bills_expenses'] ?? 0)}';

      if (!mounted) return;
      if (downloaded) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Full JSON backup downloaded ($filename) • $summary'),
          ),
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.backup_outlined, size: 20),
                SizedBox(width: 8),
                Expanded(child: Text('Full Database Backup Ready')),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('File: $filename',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(summary),
                  const SizedBox(height: 10),
                  const Text(
                    'Copy the full JSON backup below and save it to Google Drive, Notes, or safe storage.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: pretty));
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Full JSON backup copied to clipboard.'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.copy_outlined, size: 16),
                label: const Text('Copy Backup JSON'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Backup failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _printColor(MonthlyAuditReport report) async {
    setState(() => _printing = true);
    try {
      await _pdfService.printAuditColor(report);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Print error: $e')));
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _downloadColorPdf(MonthlyAuditReport report) async {
    setState(() => _printing = true);
    try {
      await _pdfService.shareOrDownloadAudit(report);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Export error: $e')));
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final selectedMonth = ref.watch(auditMonthProvider);
    final auditAsync = ref.watch(monthlyAuditProvider);
    final report = auditAsync.asData?.value;

    final years = [
      for (var y = 2024; y <= DateTime.now().year + 2; y++) y,
    ];
    if (!years.contains(selectedMonth.year)) years.add(selectedMonth.year);
    years.sort();

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Previous Month',
                    onPressed: () =>
                        ref.read(auditMonthProvider.notifier).shiftMonths(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  DropdownButton<int>(
                    value: selectedMonth.month,
                    items: [
                      for (var m = 1; m <= 12; m++)
                        DropdownMenuItem(
                          value: m,
                          child: Text(_monthNames[m - 1]),
                        ),
                    ],
                    onChanged: (m) {
                      if (m != null) {
                        ref
                            .read(auditMonthProvider.notifier)
                            .setMonth(DateTime(selectedMonth.year, m, 1));
                      }
                    },
                  ),
                  DropdownButton<int>(
                    value: selectedMonth.year,
                    items: [
                      for (final y in years)
                        DropdownMenuItem(value: y, child: Text('$y')),
                    ],
                    onChanged: (y) {
                      if (y != null) {
                        ref
                            .read(auditMonthProvider.notifier)
                            .setMonth(DateTime(y, selectedMonth.month, 1));
                      }
                    },
                  ),
                  IconButton(
                    tooltip: 'Next Month',
                    onPressed: () =>
                        ref.read(auditMonthProvider.notifier).shiftMonths(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  if (report != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color:
                            report.isMonthClosed ? p.positiveBg : p.warningBg,
                        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                        border: Border.all(
                          color: (report.isMonthClosed ? p.positive : p.warning)
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        report.isMonthClosed
                            ? 'CLOSED MONTH AUDIT'
                            : 'LIVE MONTH AUDIT',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color:
                              report.isMonthClosed ? p.positive : p.warning,
                        ),
                      ),
                    ),
                ],
              ),
              if (!isGuest)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _backingUp ? null : _exportFullJsonBackup,
                      icon: const Icon(Icons.download_outlined, size: 17),
                      label: Text(_backingUp ? 'Exporting...' : 'Backup JSON'),
                    ),
                    OutlinedButton.icon(
                      onPressed: (report == null || _printing)
                          ? null
                          : () => _downloadColorPdf(report),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                      label: const Text('Save Color PDF'),
                    ),
                    FilledButton.icon(
                      onPressed: (report == null || _printing)
                          ? null
                          : () => _printColor(report),
                      icon: const Icon(Icons.print_outlined, size: 17),
                      label: Text(_printing ? 'Preparing...' : 'Color Print'),
                    ),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.warningBg,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(
                      color: p.warning.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.visibility_outlined,
                          size: 14, color: p.warning),
                      const SizedBox(width: 6),
                      Text(
                        'GUEST • READ-ONLY AUDIT',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: p.warning,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (auditAsync.isLoading) const LinearProgressIndicator(),
        if (auditAsync.hasError)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Error loading audit: ${auditAsync.error}',
                style: TextStyle(color: p.negative)),
          )
        else if (report != null)
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => ref.invalidate(monthlyAuditProvider),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _AuditHeaderBanner(report: report),
                  const SizedBox(height: 16),
                  _AuditCashBoxCard(report: report),
                  const SizedBox(height: 16),
                  _AuditWorksSection(works: report.works),
                  const SizedBox(height: 16),
                  _AuditWorkforceSection(workforce: report.workforce),
                  const SizedBox(height: 16),
                  _AuditBillsSection(items: report.billsExpenses),
                  const SizedBox(height: 16),
                  _AuditOwnersSection(owners: report.owners),
                  if (!isGuest) ...[
                    const SizedBox(height: 16),
                    _AuditBackupSection(
                      backingUp: _backingUp,
                      onBackup: _exportFullJsonBackup,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _AuditHeaderBanner extends StatelessWidget {
  const _AuditHeaderBanner({required this.report});
  final MonthlyAuditReport report;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final pm = report.profitMerge;
    final cb = report.cashBox;
    final netPos = pm.mergedNetProfitPaisa >= 0;

    return Card(
      color: p.heroBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        side: BorderSide(color: p.brass, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OVERALL MONTHLY AUDIT • ${report.monthLabel.toUpperCase()}',
                      style: const TextStyle(
                        color: SksColors.brassDark,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Period: ${report.periodStart} to ${report.periodEnd}',
                      style: const TextStyle(
                        color: SksColors.textSecondaryDark,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${netPos ? 'NET PROFIT' : 'NET LOSS'}: ${Money(pm.mergedNetProfitPaisa).format(showPlusSign: true)}',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: netPos ? SksColors.positiveDark : SksColors.negativeDark,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (ctx, c) {
                final cols = c.maxWidth >= 820
                    ? 4
                    : c.maxWidth >= 500
                        ? 2
                        : 1;
                final w = (c.maxWidth - (cols - 1) * 10) / cols;
                final stats = [
                  (
                    'CLOSING CASH BOX',
                    Money(cb.closingBalancePaisa).format(),
                    cb.closingBalancePaisa >= 0
                        ? SksColors.positiveDark
                        : SksColors.negativeDark,
                  ),
                  (
                    "MONTH WORK'S PROFIT",
                    Money(pm.worksProfitPaisa).format(showPlusSign: true),
                    pm.worksProfitPaisa >= 0
                        ? SksColors.positiveDark
                        : SksColors.negativeDark,
                  ),
                  (
                    'BILLS + EXP + SALARIES',
                    Money(pm.companyInvestTotalPaisa).format(),
                    SksColors.warningDark,
                  ),
                  (
                    'MONTH DUE (CLIENT / PAYABLE)',
                    '${Money(pm.clientDuePaisa).format()} / ${Money(pm.unpaidBillsPaisa + pm.pendingSalariesPaisa).format()}',
                    const Color(0xFFFFFFFF),
                  ),
                ];
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final s in stats)
                      Container(
                        width: w,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0x18FFFFFF),
                          borderRadius:
                              BorderRadius.circular(SksSpacing.radiusSm),
                          border: Border.all(color: const Color(0x28FFFFFF)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.$1,
                              style: const TextStyle(
                                color: SksColors.textSecondaryDark,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              s.$2,
                              style: TextStyle(
                                color: s.$3,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditCashBoxCard extends StatelessWidget {
  const _AuditCashBoxCard({required this.report});
  final MonthlyAuditReport report;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final cb = report.cashBox;
    final rows = [
      ('Opening Cash Box Balance', Money(cb.openingBalancePaisa).format(), p.textPrimary),
      ('Month Cash In (+ Client Collections)', '+${Money(cb.cashInPaisa).format()}', p.positive),
      ('Work Expenses (from Cash Box)', '−${Money(cb.workExpBoxPaisa).format()}', p.negative),
      ('Staff & Manager Salaries (from Cash Box)', '−${Money(cb.staffPaidBoxPaisa).format()}', p.negative),
      ('Bills & Company Expenses (from Cash Box)', '−${Money(cb.billsPaidBoxPaisa).format()}', p.negative),
      ('Owner Withdrawals (from Cash Box)', '−${Money(cb.ownerDrawBoxPaisa).format()}', p.negative),
      (
        'Closing Cash Box Balance',
        Money(cb.closingBalancePaisa).format(),
        cb.closingBalancePaisa >= 0 ? p.positive : p.negative,
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '1. COMPANY CASH BOX RECONCILIATION',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < rows.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: i == rows.length - 1
                      ? (cb.closingBalancePaisa >= 0
                          ? p.positiveBg
                          : p.negativeBg)
                      : (i.isOdd ? p.surfaceAlt : null),
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        rows[i].$1,
                        style: TextStyle(
                          fontWeight: i == rows.length - 1
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    Text(
                      rows[i].$2,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: rows[i].$3,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AuditWorksSection extends StatelessWidget {
  const _AuditWorksSection({required this.works});
  final List<AuditWorkItem> works;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "2. WORK'S & CONTRACTS (${works.length})",
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (works.isEmpty)
              Text('No works recorded in this month.',
                  style: TextStyle(color: p.textSecondary))
            else
              for (final w in works)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${w.workCode} • ${w.title} (${w.status.toUpperCase()})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Contract: ${Money(w.contractAmountPaisa).format()} • Cost: ${Money(w.expensePaisa).format()} • Collected: ${Money(w.collectedPaisa).format()} • Due: ${Money(w.clientDuePaisa).format()}',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        Money(w.netProfitPaisa).format(showPlusSign: true),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: w.netProfitPaisa >= 0 ? p.positive : p.negative,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _AuditWorkforceSection extends StatelessWidget {
  const _AuditWorkforceSection({required this.workforce});
  final List<AuditWorkforceItem> workforce;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '3. MANAGERS & STAFF PAYROLL (${workforce.length})',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (workforce.isEmpty)
              Text('No active managers or staff recorded.',
                  style: TextStyle(color: p.textSecondary))
            else
              for (final s in workforce)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s.fullName} (${s.roleType.toUpperCase()})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Rate: ${Money(s.monthlySalaryPaisa).format()} • Accrued: ${Money(s.accruedInMonthPaisa).format()} • Paid: ${Money(s.paidInMonthPaisa).format()}',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'PENDING END',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: p.textMuted,
                            ),
                          ),
                          Text(
                            Money(s.pendingEndPaisa).format(),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: s.pendingEndPaisa > 0
                                  ? p.warning
                                  : p.positive,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _AuditBillsSection extends StatelessWidget {
  const _AuditBillsSection({required this.items});
  final List<AuditBillItem> items;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '4. BILLS & COMPANY EXPENSES (${items.length})',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              Text('No bills or company expenses recorded in this month.',
                  style: TextStyle(color: p.textSecondary))
            else
              for (final b in items)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${b.title} (${b.sector.toUpperCase()} • ${b.isPaid ? 'PAID' : 'UNPAID'})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${b.txDate} • ${b.category} • ${b.paymentSource.replaceAll('_', ' ')}',
                  ),
                  trailing: Text(
                    Money(b.amountPaisa).format(),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: b.isPaid ? p.textPrimary : p.negative,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _AuditOwnersSection extends StatelessWidget {
  const _AuditOwnersSection({required this.owners});
  final List<AuditOwnerItem> owners;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '5. OWNERS ACTIVITY & BALANCES (${owners.length})',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (owners.isEmpty)
              Text('No owners recorded yet.',
                  style: TextStyle(color: p.textSecondary))
            else
              for (final o in owners)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(
                              'Deposit: ${Money(o.depositMonthPaisa).format()} • Own Draw: ${Money(o.ownerWithdrawMonthPaisa).format()} • Co. Box Draw: ${Money(o.boxWithdrawMonthPaisa).format()} • Direct Spend: ${Money(o.directSpendMonthPaisa).format()}',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        Money(o.currentBalancePaisa).format(showPlusSign: true),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: o.currentBalancePaisa >= 0
                              ? p.positive
                              : p.negative,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _AuditBackupSection extends StatelessWidget {
  const _AuditBackupSection({
    required this.backingUp,
    required this.onBackup,
  });

  final bool backingUp;
  final VoidCallback onBackup;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (ctx, c) {
            final info = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '6. OFFLINE DATABASE BACKUP (JSON)',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Download a complete snapshot of Owners, Managers, Staff, Works, Bills, Expenses & all transactions.',
                  style: TextStyle(fontSize: 12, color: p.textSecondary),
                ),
              ],
            );
            final btn = FilledButton.tonalIcon(
              onPressed: backingUp ? null : onBackup,
              icon: const Icon(Icons.backup_outlined, size: 17),
              label: Text(
                backingUp ? 'Exporting Backup...' : 'Download Full Backup (.json)',
              ),
            );
            if (c.maxWidth >= 680) {
              return Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 12),
                  btn,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                const SizedBox(height: 12),
                btn,
              ],
            );
          },
        ),
      ),
    );
  }
}
