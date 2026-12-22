import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SyncHealth { liveSynced, syncing, offline }

class SyncStatusNotifier extends Notifier<SyncHealth> {
  @override
  SyncHealth build() => SyncHealth.offline;

  void setStatus(SyncHealth status) {
    state = status;
  }
}

final syncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncHealth>(
  SyncStatusNotifier.new,
);
