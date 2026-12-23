import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sync/sync_status.dart';
import '../../core/theme/sks_tokens.dart';
import '../../l10n/app_localizations.dart';

class SyncStatusPill extends ConsumerWidget {
  const SyncStatusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    final l10n = AppLocalizations.of(context)!;
    final p = SksPalette.of(context);

    final (label, fg, bg, border) = switch (status) {
      SyncHealth.liveSynced => (
        l10n.syncLive,
        p.positive,
        p.positiveBg,
        p.positive.withValues(alpha: 0.35),
      ),
      SyncHealth.syncing => (
        l10n.syncSyncing,
        p.warning,
        p.warningBg,
        p.warning.withValues(alpha: 0.35),
      ),
      SyncHealth.offline => (
        l10n.syncOffline,
        p.textSecondary,
        p.surfaceAlt,
        p.border,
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
