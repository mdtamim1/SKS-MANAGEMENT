import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/sks_tokens.dart';
import '../../domain/ledger_models.dart';

String formatRoleShort(String role) => switch (role) {
      'super_admin' => 'Super Admin',
      'owner' => 'Owner',
      'manager' => 'Manager',
      'staff' => 'Staff',
      _ => role,
    };

String formatLocalTimestamp(DateTime dt) {
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

String escapeCsvCell(Object? value) {
  final raw = (value ?? '').toString();
  final needsQuotes =
      raw.contains(',') || raw.contains('"') || raw.contains('\n') || raw.contains('\r');
  if (!needsQuotes) return raw;
  return '"${raw.replaceAll('"', '""')}"';
}

String buildJobsCsv(List<JobProfitSummary> jobs) {
  final lines = <String>[
    [
      'Job Code',
      'Title',
      'Work Date',
      'Due Date',
      'Status',
      'Agreed Revenue (BDT)',
      'Collected (BDT)',
      'Due (BDT)',
      'Total Cost E (BDT)',
      'Net Profit P (BDT)',
      'Allocated (BDT)',
      'Allocatable Now (BDT)',
      'Created By',
      'Last Edited By',
      'Version',
    ].map(escapeCsvCell).join(','),
  ];

  for (final j in jobs) {
    lines.add(
      [
        j.jobCode,
        j.title,
        j.workDate,
        j.dueDate ?? '',
        j.status,
        (j.agreedRevenuePaisa / 100).toStringAsFixed(2),
        (j.collectedPaisa / 100).toStringAsFixed(2),
        (j.duePaisa / 100).toStringAsFixed(2),
        (j.totalCostEPaisa / 100).toStringAsFixed(2),
        (j.netProfitPPaisa / 100).toStringAsFixed(2),
        (j.alreadyAllocatedPaisa / 100).toStringAsFixed(2),
        (j.allocatableNowPaisa / 100).toStringAsFixed(2),
        '${j.createdByName} (${formatRoleShort(j.createdByRole)})',
        '${j.lastEditedByName} (${formatRoleShort(j.lastEditedByRole)})',
        j.version,
      ].map(escapeCsvCell).join(','),
    );
  }
  return '${lines.join('\n')}\n';
}

String buildExpensesCsv(
  List<ExpenseRecord> expenses,
  Map<String, String> sectorNames,
) {
  final lines = <String>[
    [
      'Voucher No',
      'Title',
      'Sector',
      'Date',
      'Treatment',
      'Amount (BDT)',
      'Status',
      'Vendor',
      'Created By',
      'Last Edited By',
      'Version',
    ].map(escapeCsvCell).join(','),
  ];

  for (final e in expenses) {
    lines.add(
      [
        e.voucherNo,
        e.title,
        sectorNames[e.sectorId] ?? e.sectorId,
        e.expenseDate,
        e.treatment,
        (e.amountPaisa / 100).toStringAsFixed(2),
        e.status,
        e.vendorName ?? '',
        '${e.createdByName} (${formatRoleShort(e.createdByRole)})',
        '${e.lastEditedByName} (${formatRoleShort(e.lastEditedByRole)})',
        e.version,
      ].map(escapeCsvCell).join(','),
    );
  }
  return '${lines.join('\n')}\n';
}

/// Tactile Swiss-grid attribution chip displaying creator and last editor metadata.
class AttributionChip extends StatelessWidget {
  const AttributionChip({
    super.key,
    required this.createdByName,
    required this.createdByRole,
    required this.lastEditedByName,
    required this.lastEditedByRole,
    required this.lastEditedAt,
    required this.version,
    this.compact = false,
  });

  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? SksColors.surfaceAltDark : SksColors.surfaceAlt;
    final border = isDark ? SksColors.borderDark : SksColors.border;
    final textColor = isDark ? SksColors.textSecondaryDark : SksColors.textSecondary;

    final createdStr = '$createdByName (${formatRoleShort(createdByRole)})';
    final editedStr = '$lastEditedByName (${formatRoleShort(lastEditedByRole)})';

    return InkWell(
      borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
      onTap: () {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Hishab & Edit Attribution'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InfoRow(label: 'Hishab by', value: createdStr),
                const SizedBox(height: 8),
                _InfoRow(label: 'Last edited by', value: editedStr),
                const SizedBox(height: 8),
                _InfoRow(
                  label: 'Last edited at',
                  value: formatLocalTimestamp(lastEditedAt),
                ),
                const SizedBox(height: 8),
                _InfoRow(label: 'Record version', value: 'v$version'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      },
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 3 : 4,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_edu, size: compact ? 12 : 13, color: textColor),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                compact
                    ? 'Hishab: $createdStr • v$version'
                    : 'Hishab by: $createdStr • Edited by: $editedStr',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: compact ? 10.5 : 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: SksColors.textMuted,
              ),
        ),
        const SizedBox(height: 2),
        Text(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, String label) = switch (status) {
      'posted' || 'settled' || 'active' => (
          SksColors.positiveBg,
          SksColors.positive,
          status.toUpperCase(),
        ),
      'pending_approval' => (
          SksColors.warningBg,
          SksColors.warning,
          'PENDING APPROVAL',
        ),
      'rejected' || 'voided' => (
          SksColors.negativeBg,
          SksColors.negative,
          status.toUpperCase(),
        ),
      _ => (
          SksColors.surfaceAlt,
          SksColors.textSecondary,
          status.replaceAll('_', ' ').toUpperCase(),
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
