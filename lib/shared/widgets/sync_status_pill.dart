import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sync/sync_status.dart';
import '../../core/theme/sks_tokens.dart';
import '../../l10n/app_localizations.dart';

class SyncStatusPill extends ConsumerWidget {
  const SyncStatusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    final l10n = AppLocalizations.of(context)!;

    final (label, fg, bg, border) = switch (status) {
      SyncHealth.liveSynced => (
        l10n.syncLive,
        SksColors.positive,
        SksColors.positiveBg,
        SksColors.positive.withValues(alpha: 0.28),
      ),
      SyncHealth.syncing => (
        l10n.syncSyncing,
        SksColors.warning,
        SksColors.warningBg,
        SksColors.warning.withValues(alpha: 0.28),
      ),
      SyncHealth.offline => (
        l10n.syncOffline,
        SksColors.textSecondary,
        SksColors.surfaceAlt,
        SksColors.border,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
