// The sync an open app runs on its own: the figures on screen stay
// recent without anyone pulling the list down.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'state.dart';

/// How often the wallets are synced again while the app is open on
/// them. Live hears only what moves, and not always every wallet: an
/// open app that waited on it alone would show figures hours old.
const Duration syncRefreshEvery = Duration(minutes: 10);

/// How often the rule is looked at while the app stays open: a due
/// sync starts within this much of falling due.
const Duration _lookEvery = Duration(minutes: 1);

/// Whether [wallets], the network's on screen, are due a sync of them
/// all at [now]: one of them last synced [syncRefreshEvery] ago or
/// more, or never; no sync of every wallet runs; and none began within
/// [syncRefreshEvery], at [lastAttempt], whoever asked for it and
/// whatever came of it: a failure waits as long as a success before it
/// is tried again, and never loops.
bool syncRefreshDue(
  List<WalletMeta> wallets, {
  required bool syncingAll,
  required DateTime? lastAttempt,
  required DateTime now,
}) {
  if (syncingAll) return false;
  if (lastAttempt != null && now.difference(lastAttempt) < syncRefreshEvery) {
    return false;
  }
  final seconds = now.millisecondsSinceEpoch ~/ 1000;
  return wallets.any((wallet) {
    final stamp = wallet.lastSync;
    return stamp == null || seconds - stamp.at >= syncRefreshEvery.inSeconds;
  });
}

/// Syncs every wallet of the network on screen when [syncRefreshDue]
/// says so, as the sync button would. Looked at as soon as the app is
/// on screen, then every minute while it stays there; out of sight, no
/// clock runs and nothing reaches the core.
///
/// The home listens to it for as long as it is mounted, under the
/// pages pushed over it too: their figures are the same. The lock
/// takes the home out of the tree, and this with it.
class SyncRefresh extends Notifier<void> {
  @override
  void build() {
    if (!ref.watch(appInFrontProvider)) return;
    final timer = Timer.periodic(_lookEvery, (_) => _look());
    ref.onDispose(timer.cancel);
    // At once, but off the build: starting a sync moves provider state,
    // which a build in progress must not. A clock stopped meanwhile, the
    // app gone again, takes the look with it.
    scheduleMicrotask(() {
      if (timer.isActive) _look();
    });
  }

  void _look() {
    final network = ref.read(settingsProvider).value?.activeNetwork;
    final wallets = ref.read(walletsProvider).value;
    if (network == null || wallets == null) return;
    final sync = ref.read(syncProvider.notifier);
    final due = syncRefreshDue(
      wallets,
      syncingAll: ref.read(syncProvider).syncingAll != null,
      lastAttempt: sync.lastSyncAllStarted,
      now: sync.clock(),
    );
    if (!due) return;
    // A sync of every wallet that did not answer at all leaves each
    // wallet as the core said it stands, as it does from the button;
    // the next look asks again, ten minutes on.
    unawaited(sync.syncAll(network).then((_) {}, onError: (Object _) {}));
  }
}

final syncRefreshProvider = NotifierProvider.autoDispose<SyncRefresh, void>(
  SyncRefresh.new,
);
