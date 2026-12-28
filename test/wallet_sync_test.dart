import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/state.dart';

import 'fakes.dart';
import 'wallet_sync_state_test.dart' show containerOf, heldSyncAll;

void main() {
  group('the sync of each wallet', () {
    test(
      'a wallet already in a sync of every wallet is not synced twice',
      () async {
        final bridge = heldSyncAll();
        final container = containerOf(bridge);
        final sync = container.read(syncProvider.notifier);

        final all = sync.syncAll(Network.mainnet);
        await pumpEventQueue();
        // The wallet's own refresh, asked while the sync of every wallet
        // still runs: that sync covers it.
        expect(await sync.syncWallet('w1'), isNull);
        expect(bridge.syncWalletCalls, 0);

        bridge.syncAllGate!.complete();
        await all;
      },
    );

    test('a wallet added during a sync of every wallet has a first sync of '
        'its own once that one ends', () async {
      final bridge = heldSyncAll();
      final container = containerOf(bridge);
      final sync = container.read(syncProvider.notifier);

      final all = sync.syncAll(Network.mainnet);
      await pumpEventQueue();
      // The sync of every wallet listed w1 and w2 before w3 was added:
      // w3 waits for it, and says it syncs meanwhile.
      final added = sync.syncAdded('w3');
      await pumpEventQueue();
      expect(bridge.syncWalletCalls, 0);
      expect(container.read(syncProvider).isSyncing('w3'), isTrue);

      bridge.syncAllGate!.complete();
      await all;
      expect(await added, isNotNull);
      expect(bridge.syncWalletCalls, 1);
      expect(container.read(syncProvider).of('w3'), isA<WalletSyncIdle>());
    });

    test('a wallet added during a sync of every wallet that fails is still '
        'synced, and the next one added does not wait', () async {
      final bridge = heldSyncAll()
        ..onSyncAll = (_) => throw Exception('no server answers');
      final container = containerOf(bridge);
      final sync = container.read(syncProvider.notifier);

      final all = sync.syncAll(Network.mainnet);
      await pumpEventQueue();
      final added = sync.syncAdded('w3');

      bridge.syncAllGate!.complete();
      await expectLater(all, throwsException);
      expect(await added, isNotNull);
      expect(bridge.syncWalletCalls, 1);

      await sync.syncAdded('w4');
      expect(bridge.syncWalletCalls, 2);
    });

    test('a wallet added with no sync under way is synced at once', () async {
      final bridge = FakeBridge()..syncGate = Completer<void>();
      final container = containerOf(bridge);

      final added = container.read(syncProvider.notifier).syncAdded('w3');
      await pumpEventQueue();
      expect(bridge.syncWalletCalls, 1);
      expect(container.read(syncProvider).isSyncing('w3'), isTrue);

      bridge.syncGate!.complete();
      await added;
    });

    test('wallets restored during a sync of every wallet are synced by '
        'another one once it ends', () async {
      final bridge = heldSyncAll();
      final container = containerOf(bridge);
      final sync = container.read(syncProvider.notifier);

      final all = sync.syncAll(Network.mainnet);
      await pumpEventQueue();
      // The sync under way listed the wallets before the restore.
      final restored = sync.syncRestored(Network.mainnet);
      await pumpEventQueue();

      bridge.syncAllGate!.complete();
      await all;
      expect(await restored, isNotNull);
      expect(bridge.syncAllCalls, 2);
    });
  });
}
