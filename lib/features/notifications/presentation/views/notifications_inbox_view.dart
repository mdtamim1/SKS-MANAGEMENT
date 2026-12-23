import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/auth/auth_models.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../ledger/presentation/ledger_providers.dart';
import '../../../ledger/presentation/widgets/attribution_chip.dart';
import '../../../workforce/domain/workforce_models.dart';
import '../../../workforce/presentation/workforce_providers.dart';
import '../../domain/notification_models.dart';
import '../notification_providers.dart';

class NotificationsInboxView extends ConsumerStatefulWidget {
  const NotificationsInboxView({
    super.key,
    required this.canScanOverdue,
    required this.canDispatch,
  });

  final bool canScanOverdue;
  final bool canDispatch;

  @override
  ConsumerState<NotificationsInboxView> createState() =>
      _NotificationsInboxViewState();
}

class _NotificationsInboxViewState
    extends ConsumerState<NotificationsInboxView> {
  String _categoryFilter = 'all';
  bool _unreadOnly = false;
  bool _busyAction = false;

  Future<void> _markAllRead() async {
    setState(() => _busyAction = true);
    try {
      final count = await ref.read(notificationRepositoryProvider).markAllRead();
      invalidateAllNotificationProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Marked $count notification(s) as read.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _scanOverdue() async {
    setState(() => _busyAction = true);
    try {
      final created =
          await ref.read(notificationRepositoryProvider).scanOverdueReceivables();
      invalidateAllNotificationProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              created > 0
                  ? 'Created $created overdue receivable alert(s).'
                  : 'No new >=7-day overdue invoices found.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Scan failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _dispatchNow() async {
    setState(() => _busyAction = true);
    try {
      final res =
          await ref.read(notificationRepositoryProvider).dispatchDeliveries();
      invalidateAllNotificationProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Dispatched: processed=${res['processed']}, sent=${res['sent']}, failed=${res['failed']}, skipped=${res['skipped']}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dispatch failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _downloadSlipFromNotification(AppNotification n) async {
    final auth = ref.read(authControllerProvider);
    if (auth is! AuthAuthenticated) return;
    final profile = auth.profile;

    final meta = n.metadata;
    final payouts =
        ref.read(payoutsProvider(profile.id)).asData?.value ?? const <PayoutRecord>[];
    final payoutId = meta['payout_id'] as String?;

    final matched = payoutId != null
        ? payouts.where((p) => p.id == payoutId).firstOrNull
        : null;

    final record = matched ??
        PayoutRecord(
          id: payoutId ?? n.entityId ?? n.id,
          payoutNo: (meta['payout_no'] as String?) ?? 'PAY-SLIP',
          personId: profile.id,
          payoutDate: (meta['payout_date'] as String?) ??
              n.createdAt.toIso8601String().substring(0, 10),
          payoutKind: 'salary',
          grossSettledPaisa: (meta['gross_settled_paisa'] as num?)?.toInt() ?? 0,
          advanceRecoveredPaisa:
              (meta['advance_recovered_paisa'] as num?)?.toInt() ?? 0,
          cashPaidPaisa: (meta['cash_paid_paisa'] as num?)?.toInt() ?? 0,
          channel: (meta['channel'] as String?) ?? 'Cash',
          status: 'posted',
          createdByName: 'SKS MANAGEMENT',
          createdByRole: 'owner',
          lastEditedByName: 'SKS MANAGEMENT',
          lastEditedByRole: 'owner',
          lastEditedAt: n.createdAt,
          version: 1,
        );

    await ref.read(payslipPdfServiceProvider).shareOrDownloadPayslip(
          payout: record,
          recipientName: profile.fullName,
          recipientStaffCode: profile.staffCode,
          designation: profile.designation,
        );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(localeProvider).languageCode;
    final notifsAsync = ref.watch(notificationsProvider);
    final all = notifsAsync.asData?.value ?? const <AppNotification>[];

    final unreadCount = all.where((n) => n.isUnread).length;
    final filtered = all.where((n) {
      if (_unreadOnly && !n.isUnread) return false;
      if (_categoryFilter != 'all' && n.category != _categoryFilter) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<String>(
                value: _categoryFilter,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All Categories')),
                  DropdownMenuItem(
                    value: 'pending_salary_alert',
                    child: Text('Pending Salary Alerts'),
                  ),
                  DropdownMenuItem(
                    value: 'pending_salary_staff',
                    child: Text('Monthly Pending Salary'),
                  ),
                  DropdownMenuItem(
                    value: 'payout_received',
                    child: Text('Payout Receipts'),
                  ),
                  DropdownMenuItem(
                    value: 'salary_rate_updated',
                    child: Text('Salary Rate Updates'),
                  ),
                  DropdownMenuItem(
                    value: 'approval_requested',
                    child: Text('Approval Requests'),
                  ),
                  DropdownMenuItem(
                    value: 'approval_decided',
                    child: Text('Approval Decisions'),
                  ),
                  DropdownMenuItem(
                    value: 'overdue_receivable',
                    child: Text('Overdue Receivables'),
                  ),
                  DropdownMenuItem(
                    value: 'edit_security_alert',
                    child: Text('Security Alerts'),
                  ),
                  DropdownMenuItem(
                    value: 'session_displaced',
                    child: Text('Session Events'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _categoryFilter = v);
                },
              ),
              FilterChip(
                label: Text('Unread ($unreadCount)'),
                selected: _unreadOnly,
                onSelected: (v) => setState(() => _unreadOnly = v),
              ),
              OutlinedButton.icon(
                onPressed: _busyAction || unreadCount == 0 ? null : _markAllRead,
                icon: const Icon(Icons.done_all, size: 16),
                label: const Text('Mark All Read'),
              ),
              if (widget.canScanOverdue)
                OutlinedButton.icon(
                  onPressed: _busyAction ? null : _scanOverdue,
                  icon: const Icon(Icons.schedule_outlined, size: 16),
                  label: const Text('Scan Overdue Due'),
                ),
              if (widget.canDispatch)
                FilledButton.icon(
                  onPressed: _busyAction ? null : _dispatchNow,
                  icon: const Icon(Icons.send_outlined, size: 16),
                  label: const Text('Dispatch Email & Push'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (notifsAsync.isLoading || _busyAction) const LinearProgressIndicator(),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text('No notifications in this view.'),
                )
              : RefreshIndicator(
                  onRefresh: () async =>
                      invalidateAllLedgerProviders(ref.invalidate),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final n = filtered[idx];
                      final accent = switch (n.category) {
                        'payout_received' => SksColors.positive,
                        'pending_salary_alert' ||
                        'pending_salary_staff' ||
                        'salary_rate_updated' =>
                          SksColors.brass,
                        'edit_security_alert' ||
                        'session_displaced' ||
                        'overdue_receivable' =>
                          SksColors.negative,
                        'approval_requested' || 'approval_decided' =>
                          SksColors.warning,
                        _ => SksColors.inkNavy,
                      };

                      return Card(
                        color: n.isUnread
                            ? SksColors.surfaceAlt
                            : Theme.of(context).colorScheme.surface,
                        child: InkWell(
                          borderRadius:
                              BorderRadius.circular(SksSpacing.radiusMd),
                          onTap: () async {
                            if (n.isUnread) {
                              await ref
                                  .read(notificationRepositoryProvider)
                                  .markRead(n.id);
                              invalidateAllNotificationProviders(ref.invalidate);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    if (n.isUnread)
                                      Container(
                                        width: 8,
                                        height: 8,
                                        margin: const EdgeInsets.only(right: 8),
                                        decoration: BoxDecoration(
                                          color: accent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    Expanded(
                                      child: Text(
                                        n.titleFor(lang),
                                        style: TextStyle(
                                          fontWeight: n.isUnread
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      formatLocalTimestamp(n.createdAt),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: SksColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  n.bodyFor(lang),
                                  style: const TextStyle(fontSize: 13),
                                ),
                                if (n.category == 'payout_received') ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (n.metadata['cash_paid_paisa'] != null)
                                        Text(
                                          'Cash Paid: ${Money((n.metadata['cash_paid_paisa'] as num).toInt()).format()} (${n.metadata['channel'] ?? 'Cash'})',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: SksColors.positive,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      OutlinedButton.icon(
                                        onPressed: () =>
                                            _downloadSlipFromNotification(n),
                                        icon: const Icon(
                                          Icons.picture_as_pdf_outlined,
                                          size: 16,
                                        ),
                                        label: const Text('PDF Payslip'),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
