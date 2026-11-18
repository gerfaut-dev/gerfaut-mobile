import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/app.dart';
import 'package:gerfaut/src/disguise.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/state.dart';
import 'package:gerfaut/src/sync_refresh.dart';

import 'fakes.dart';

final _start = DateTime.utc(2026, 11, 18, 12);

SyncStamp _at(DateTime when) => SyncStamp(
  at: when.millisecondsSinceEpoch ~/ 1000,
  tipHeight: 100,
  backend: 'mempool.space',
);

/// A vault opened before, on [wallets], whose syncs all fail: no sync
/// makes a figure fresh, and only the spacing of the tries is left.
FakeBridge _failing(List<WalletMeta> wallets) {
  return FakeBridge(
      wallets: wallets,
      settings: const Settings(
        preferences: kPreferences,
        activeNetwork: Network.mainnet,
        backends: {},
        appPrefs: {'onboarding.seen': '1'},
      ),
    )
    ..onSyncAll = (_) => SyncAllReport(
      reports: const [],
      failures: [
        for (final wallet in wallets)
          SyncFailure(walletId: wallet.id, message: 'timed out'),
      ],
    );
}

/// The app on [bridge], its syncs timed by a clock the test moves along
/// with the timers.
class _Open {
  _Open(this.tester, this.bridge);

  final WidgetTester tester;
  final FakeBridge bridge;
  DateTime now = _start;

  Future<void> launch() async {
    await tester.pumpWidget(
      ProviderScope(
        retry: noRetry,
        overrides: [
          bridgeProvider.overrideWithValue(bridge),
          disguiseServiceProvider.overrideWithValue(FakeDisguise()),
          syncProvider.overrideWith(() => SyncController(clock: () => now)),
        ],
        child: const GerfautApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  /// Lets [minutes] go by, a minute at a time, the clock with them.
  Future<void> wait(int minutes) async {
    for (var i = 0; i < minutes; i++) {
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
    }
  }

  int get syncs => bridge.syncAllCalls;
}

void main() {
  group('when an open app is due a sync of every wallet', () {
    final now = _start;
    WalletMeta synced(Duration ago, {String id = 'w1'}) =>
        makeMeta(id: id, lastSync: _at(now.subtract(ago)));

    test('once the least fresh wallet last synced ten minutes ago', () {
      final fresh = synced(Duration.zero, id: 'w2');
      bool due(Duration ago) => syncRefreshDue(
        [fresh, synced(ago)],
        syncingAll: false,
        lastAttempt: null,
        now: now,
      );
      expect(due(const Duration(minutes: 9, seconds: 59)), isFalse);
      expect(due(const Duration(minutes: 10)), isTrue);
    });

    test('at once for a wallet that never synced', () {
      expect(
        syncRefreshDue(
          [synced(Duration.zero), makeMeta(id: 'w2')],
          syncingAll: false,
          lastAttempt: null,
          now: now,
        ),
        isTrue,
      );
    });

    test('not while one runs, nor within ten minutes of the last try', () {
      final old = [synced(const Duration(hours: 1))];
      expect(
        syncRefreshDue(old, syncingAll: true, lastAttempt: null, now: now),
        isFalse,
      );
      bool due(Duration since) => syncRefreshDue(
        old,
        syncingAll: false,
        lastAttempt: now.subtract(since),
        now: now,
      );
      expect(due(const Duration(minutes: 9, seconds: 59)), isFalse);
      expect(due(const Duration(minutes: 10)), isTrue);
    });

    test('never with no wallet', () {
      expect(
        syncRefreshDue(
          const [],
          syncingAll: false,
          lastAttempt: null,
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('an open app syncs its wallets on its own', () {
    testWidgets('a failure is tried again ten minutes on, not before', (
      tester,
    ) async {
      final open = _Open(
        tester,
        _failing([
          makeMeta(lastSync: _at(_start.subtract(const Duration(hours: 1)))),
        ]),
      );
      await open.launch();
      // The sync of the start, once per launch, whatever came before.
      expect(open.syncs, 1);

      await open.wait(9);
      expect(open.syncs, 1);
      await open.wait(2);
      expect(open.syncs, 2);

      await open.wait(8);
      expect(open.syncs, 2);
      await open.wait(3);
      expect(open.syncs, 3);
    });

    testWidgets('waits for the least fresh wallet to be ten minutes old', (
      tester,
    ) async {
      final open = _Open(
        tester,
        _failing([
          makeMeta(lastSync: _at(_start.subtract(const Duration(hours: 1)))),
        ]),
      );
      await open.launch();
      await open.wait(5);

      // Live syncs the wallet meanwhile, and the list is read again.
      open.bridge.wallets = [makeMeta(lastSync: _at(open.now))];
      open.container.invalidate(walletsProvider);
      await tester.pump();

      // Ten minutes after the start, the figure is only five old.
      await open.wait(9);
      expect(open.syncs, 1);
      await open.wait(2);
      expect(open.syncs, 2);
    });

    testWidgets('a sync asked by hand counts as a try', (tester) async {
      final open = _Open(
        tester,
        _failing([
          makeMeta(lastSync: _at(_start.subtract(const Duration(hours: 1)))),
        ]),
      );
      await open.launch();
      await open.wait(5);
      await tester.tap(find.byTooltip('Sync'));
      await tester.pump();
      expect(open.syncs, 2);

      await open.wait(9);
      expect(open.syncs, 2);
      await open.wait(2);
      expect(open.syncs, 3);
    });

    testWidgets('nothing out of sight, and a look the moment it is back', (
      tester,
    ) async {
      final open = _Open(
        tester,
        _failing([
          makeMeta(lastSync: _at(_start.subtract(const Duration(hours: 1)))),
        ]),
      );
      await open.launch();
      final inFront = open.container.read(appInFrontProvider.notifier);

      inFront.put(false);
      await tester.pump();
      await open.wait(30);
      expect(open.syncs, 1);

      inFront.put(true);
      await tester.pump();
      expect(open.syncs, 2);
    });

    testWidgets('nothing with no wallet', (tester) async {
      final open = _Open(tester, _failing(const []));
      await open.launch();
      await open.wait(30);
      expect(open.syncs, 0);
    });

    testWidgets('a wallet page over the home goes by the same rule', (
      tester,
    ) async {
      final meta = makeMeta(
        lastSync: _at(_start.subtract(const Duration(hours: 1))),
      );
      final open = _Open(tester, _failing([meta]))
        ..bridge.snapshots['w1'] = makeSnapshot(meta: meta);
      await open.launch();
      await tester.tap(find.text('Cold storage'));
      await tester.pumpAndSettle();

      await open.wait(11);
      expect(open.syncs, 2);

      // The page stays open while the app is out of sight.
      final inFront = open.container.read(appInFrontProvider.notifier);
      inFront.put(false);
      await tester.pump();
      await open.wait(30);
      expect(open.syncs, 2);

      inFront.put(true);
      await tester.pump();
      expect(open.syncs, 3);
    });
  });
}
