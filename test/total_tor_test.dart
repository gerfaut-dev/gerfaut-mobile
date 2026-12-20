// The total of every wallet and the Tor pill of the home screen. The
// total is the core's, each coin once; the pill says what the core says
// of the transport, never what the settings ask for.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/app.dart';
import 'package:gerfaut/screens/settings.dart';
import 'package:gerfaut/src/disguise.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/state.dart';

import 'fakes.dart';

Widget _app(FakeBridge bridge) => ProviderScope(
  retry: noRetry,
  overrides: [
    bridgeProvider.overrideWithValue(bridge),
    disguiseServiceProvider.overrideWithValue(FakeDisguise()),
  ],
  child: const GerfautApp(),
);

FakeBridge _home(List<WalletMeta> wallets) => FakeBridge(
  wallets: wallets,
  settings: const Settings(
    preferences: kPreferences,
    activeNetwork: Network.mainnet,
    backends: {},
    appPrefs: {'onboarding.seen': '1'},
  ),
);

const _stamp = SyncStamp(
  at: 1755000000,
  tipHeight: 100,
  backend: 'mempool.space',
);

/// The row of the total, and what it says.
final _total = find.byKey(const ValueKey('all-wallets'));
Finder _inTotal(Finder finder) => find.descendant(of: _total, matching: finder);

void main() {
  group('the total of every wallet', () {
    testWidgets('is not there without a wallet', (tester) async {
      final bridge = _home([]);
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      expect(find.text('No wallets yet'), findsOneWidget);
      expect(_total, findsNothing);
      expect(find.text('All wallets'), findsNothing);
    });

    testWidgets('with one wallet, is its figure', (tester) async {
      final bridge = _home([makeMeta(totalSats: 50000000, lastSync: _stamp)]);
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      expect(_inTotal(find.text('All wallets')), findsOneWidget);
      expect(
        _inTotal(find.textContaining('0.50000000', findRichText: true)),
        findsOneWidget,
      );
      expect(_inTotal(find.textContaining('not synced')), findsNothing);
    });

    testWidgets('with several, is the core\'s count, each coin once', (
      tester,
    ) async {
      // The third wallet watches an address of the first: its coin is
      // the first one's, and the core counts it once.
      final bridge =
          _home([
              makeMeta(
                id: 'w1',
                name: 'Savings',
                totalSats: 50000000,
                lastSync: _stamp,
              ),
              makeMeta(
                id: 'w2',
                name: 'Spare',
                totalSats: 30000000,
                lastSync: _stamp,
              ),
              makeMeta(
                id: 'w3',
                name: 'Watched',
                totalSats: 50000000,
                lastSync: _stamp,
              ),
            ])
            ..total = const TotalBalance(
              network: Network.mainnet,
              totalSats: 80000000,
              wallets: 3,
              unsynced: 0,
            );
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      expect(
        _inTotal(find.textContaining('0.80000000', findRichText: true)),
        findsOneWidget,
      );
      expect(
        _inTotal(find.textContaining('1.30000000', findRichText: true)),
        findsNothing,
      );
    });

    testWidgets('says how many wallets it does not count yet', (tester) async {
      final bridge = _home([
        makeMeta(id: 'w1', name: 'Savings', totalSats: 5000, lastSync: _stamp),
        makeMeta(id: 'w2', name: 'New'),
      ]);
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      expect(
        _inTotal(find.textContaining('0.00005000', findRichText: true)),
        findsOneWidget,
      );
      expect(_inTotal(find.text('1 wallet not synced yet')), findsOneWidget);
    });

    testWidgets('is a dash while no wallet has synced', (tester) async {
      final semantics = tester.ensureSemantics();
      final bridge = _home([makeMeta(id: 'w1'), makeMeta(id: 'w2', name: 'B')]);
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      // The zero of the vault is no answer.
      expect(_inTotal(find.text('—')), findsOneWidget);
      expect(
        _inTotal(find.textContaining('0.00000000', findRichText: true)),
        findsNothing,
      );
      expect(
        tester.getSemantics(_inTotal(find.byType(MergeSemantics))).label,
        allOf(contains('All wallets'), contains('Not synced yet')),
      );
      semantics.dispose();
    });

    testWidgets('never shows another network\'s figure', (tester) async {
      // What a switch leaves in hand while this network's total is read.
      final bridge = _home([makeMeta(totalSats: 5000, lastSync: _stamp)])
        ..total = const TotalBalance(
          network: Network.testnet4,
          totalSats: 100000000,
          wallets: 1,
          unsynced: 0,
        );
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      expect(
        _inTotal(find.textContaining('1.00000000', findRichText: true)),
        findsNothing,
      );
      expect(_inTotal(find.text('—')), findsOneWidget);
    });

    testWidgets('is hidden with the balances', (tester) async {
      final bridge = _home([makeMeta(totalSats: 123456, lastSync: _stamp)]);
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );

      container.read(maskedProvider.notifier).toggle();
      await tester.pump();
      expect(_inTotal(findMasked()), findsOneWidget);
      expect(
        _inTotal(find.textContaining('0.00123456', findRichText: true)),
        findsNothing,
      );

      // A dash is hidden too: masked says nothing of what is known.
      bridge.wallets = [makeMeta()];
      container.invalidate(walletsProvider);
      await tester.pumpAndSettle();
      expect(_inTotal(findMasked()), findsOneWidget);
      expect(_inTotal(find.text('—')), findsNothing);
    });
  });

  group('the Tor pill', () {
    const cases = <(TorActivity, String, String)>[
      (TorOff(), 'Tor off', 'reached directly, without Tor'),
      (TorStandby(), 'Tor not started', 'starts with the next sync'),
      (TorConnecting(40), 'Tor 40%', 'Connecting to Tor, 40 percent'),
      (TorConnecting(null), 'Tor…', 'Connecting to Tor.'),
      (TorOn(TorVia.embedded), 'Tor on', 'through the built-in Tor'),
      (TorOn(TorVia.system), 'Tor on', 'through the Tor app on this phone'),
      (
        TorFailed('the Tor proxy at 127.0.0.1:9050 refused the connection'),
        'Tor failed',
        '127.0.0.1:9050',
      ),
    ];

    for (final (activity, label, spoken) in cases) {
      testWidgets('says "$label" for ${activity.runtimeType}', (tester) async {
        final semantics = tester.ensureSemantics();
        final bridge = _home([])..torActivityAnswer = activity;
        await tester.pumpWidget(_app(bridge));
        await tester.pumpAndSettle();

        expect(find.text(label), findsOneWidget);
        final node = tester.getSemantics(
          find.byKey(ValueKey('tor-${activity.runtimeType}')),
        );
        expect(node.label, contains(spoken));
        expect(node.flagsCollection.isButton, isTrue);
        semantics.dispose();
      });
    }

    testWidgets('follows the transport as it moves', (tester) async {
      final bridge = _home([])..torActivityAnswer = const TorStandby();
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();
      expect(find.text('Tor not started'), findsOneWidget);

      bridge.torActivityAnswer = const TorConnecting(10);
      await tester.pump(torActivityEvery.otherwise);
      await tester.pumpAndSettle();
      expect(find.text('Tor 10%'), findsOneWidget);

      // Read again within the second while it connects.
      bridge.torActivityAnswer = const TorOn(TorVia.embedded);
      await tester.pump(torActivityEvery.connecting);
      await tester.pumpAndSettle();
      expect(find.text('Tor on'), findsOneWidget);
      expect(find.text('Tor 10%'), findsNothing);

      bridge.torActivityAnswer = const TorFailed('Tor stopped');
      await tester.pump(torActivityEvery.otherwise);
      await tester.pumpAndSettle();
      expect(find.text('Tor failed'), findsOneWidget);
    });

    testWidgets('speaks the reason of a failure as a sentence of its own', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final bridge = _home([])
        ..torActivityAnswer = const TorFailed(
          'no Tor proxy answers at 127.0.0.1:9050',
        );
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      final node = tester.getSemantics(
        find.byKey(const ValueKey('tor-TorFailed')),
      );
      // The node also carries the logo beside the pill.
      expect(
        node.label,
        contains('Tor failed. No Tor proxy answers at 127.0.0.1:9050.'),
      );
      semantics.dispose();
    });

    testWidgets('shows nothing before the first answer', (tester) async {
      final bridge = _home([])..torActivityAnswer = const TorOn(TorVia.system);
      await tester.pumpWidget(_app(bridge));
      // The vault is open and the bar is drawn; the core has not said
      // yet what carries the connections.
      await tester.pump();
      expect(find.text('Tor on'), findsNothing);
      expect(find.text('Tor off'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Tor on'), findsOneWidget);
    });

    testWidgets('opens the network settings', (tester) async {
      final bridge = _home([])..torActivityAnswer = const TorOff();
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tor off'));
      await tester.pumpAndSettle();
      final settings = tester.widget<SettingsScreen>(
        find.byType(SettingsScreen),
      );
      expect(settings.section, SettingsSection.network);
    });

    testWidgets('takes a full touch target', (tester) async {
      final bridge = _home([])..torActivityAnswer = const TorOff();
      await tester.pumpWidget(_app(bridge));
      await tester.pumpAndSettle();
      final size = tester.getSize(find.byKey(const ValueKey('tor-TorOff')));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    });
  });
}
