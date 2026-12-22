import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/sks_tokens.dart';
import '../../../ledger/presentation/ledger_providers.dart';
import '../../../ledger/presentation/widgets/attribution_chip.dart';
import '../../domain/notification_models.dart';
import '../notification_providers.dart';

class DeliveryMonitorView extends ConsumerStatefulWidget {
  const DeliveryMonitorView({super.key});

  @override
  ConsumerState<DeliveryMonitorView> createState() =>
      _DeliveryMonitorViewState();
}

class _DeliveryMonitorViewState extends ConsumerState<DeliveryMonitorView> {
  String _statusFilter = 'all';
  bool _dispatching = false;

  Future<void> _dispatchPending() async {
    setState(() => _dispatching = true);
    try {
      final res =
          await ref.read(notificationRepositoryProvider).dispatchDeliveries();
      invalidateAllNotificationProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Queue run: processed=${res['processed']}, sent=${res['sent']}, failed=${res['failed']}, skipped=${res['skipped']}',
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
      if (mounted) setState(() => _dispatching = false);
    }
  }

  Future<void> _retrySingle(String deliveryId) async {
    setState(() => _dispatching = true);
    try {
      await ref.read(notificationRepositoryProvider).retryDelivery(deliveryId);
      await ref.read(notificationRepositoryProvider).dispatchDeliveries();
      invalidateAllNotificationProviders(ref.invalidate);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Retry failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _dispatching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deliveriesAsync = ref.watch(notificationDeliveriesProvider);
    final all =
        deliveriesAsync.asData?.value ?? const <NotificationDeliveryRecord>[];

    final filtered = all.where((d) {
      if (_statusFilter != 'all' && d.status != _statusFilter) return false;
      return true;
    }).toList();

    final queuedCount = all.where((d) => d.status == 'queued').length;
    final failedCount = all.where((d) => d.status == 'failed').length;
    final sentCount = all.where((d) => d.status == 'sent').length;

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
                value: _statusFilter,
                items: [
                  DropdownMenuItem(value: 'all', child: Text('All (${all.length})')),
                  DropdownMenuItem(value: 'queued', child: Text('Queued ($queuedCount)')),
                  DropdownMenuItem(value: 'sent', child: Text('Sent ($sentCount)')),
                  DropdownMenuItem(value: 'failed', child: Text('Failed ($failedCount)')),
                  const DropdownMenuItem(value: 'skipped', child: Text('Skipped')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _statusFilter = v);
                },
              ),
              FilledButton.icon(
                onPressed: _dispatching ? null : _dispatchPending,
                icon: const Icon(Icons.send_outlined, size: 16),
                label: Text(
                  _dispatching ? 'Dispatching...' : 'Run Email & Push Dispatcher',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => invalidateAllLedgerProviders(ref.invalidate),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (deliveriesAsync.isLoading || _dispatching)
          const LinearProgressIndicator(),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text('No notification deliveries match this filter.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final d = filtered[idx];
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          d.channel == 'email'
                              ? Icons.email_outlined
                              : d.channel == 'fcm_push'
                                  ? Icons.notifications_active_outlined
                                  : Icons.inbox_outlined,
                        ),
                        title: Row(
                          children: [
                            Text(
                              '${d.channel.toUpperCase()} • Attempts: ${d.attemptCount}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(status: d.status),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Updated ${formatLocalTimestamp(d.updatedAt)}${d.providerMessageId != null ? ' • Provider ID: ${d.providerMessageId}' : ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            if (d.lastError != null && d.lastError!.isNotEmpty)
                              Text(
                                d.lastError!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: SksColors.negative,
                                ),
                              ),
                          ],
                        ),
                        trailing: (d.status == 'failed' || d.status == 'skipped') &&
                                d.channel != 'in_app'
                            ? OutlinedButton(
                                onPressed: _dispatching
                                    ? null
                                    : () => _retrySingle(d.id),
                                child: const Text('Retry'),
                              )
                            : null,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
