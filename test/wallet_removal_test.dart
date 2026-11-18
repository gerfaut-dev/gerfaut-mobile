import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/app.dart';
import 'package:gerfaut/screens/settings.dart';
import 'package:gerfaut/src/disguise.dart';
import 'package:gerfaut/src/format.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/notifications.dart';
import 'package:gerfaut/src/state.dart';
import 'package:gerfaut/theme/tokens.dart';

import 'fakes.dart';

/// The notifications up on the screen, each with the wallet it was
/// posted for.
class _Screen implements NotificationService {
  final List<({int id, String body, String? walletId})> up = [];

  @override
  Future<void> show(
    int id,
    String title,
    String body, {
    String? walletId,
  }) async => up.add((id: id, body: body, walletId: walletId));

  @override
  Future<void> cancelForWallet(String walletId) async =>
      up.removeWhere((notice) => notice.walletId == walletId);

  @override
  Future<void> cancelAll() async => up.clear();

  @override
  Future<bool> deliverable() async => true;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;
}

void main() {
  testWidgets('removing a wallet takes its notifications off the screen, and '
      'only those', (tester) async {
    tester.view.physicalSize = const Size(800, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cold = makeMeta(id: 'w1', name: 'Cold storage');
    final spending = makeMeta(id: 'w2', name: 'Spending');
    final bridge = FakeBridge(
      wallets: [cold, spending],
      snapshots: {
        'w1': makeSnapshot(meta: cold),
        'w2': makeSnapshot(meta: spending),
      },
      settings: const Settings(
        preferences: kPreferences,
        activeNetwork: Network.mainnet,
        backends: {},
        appPrefs: {'onboarding.seen': '1'},
      ),
    );
    final screen = _Screen();
    await tester.pumpWidget(
      ProviderScope(
        retry: noRetry,
        overrides: [
          bridgeProvider.overrideWithValue(bridge),
          disguiseServiceProvider.overrideWithValue(FakeDisguise()),
          notificationServiceProvider.overrideWithValue(screen),
        ],
        child: creditedApp(
          theme: themeFrom(GerfautTokens.light, Brightness.light),
          home: const SettingsScreen(section: SettingsSection.wallets),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Posted the way the app posts them, each for its wallet.
    await NewTxAnnouncer(screen, bridge).announce(
      const [
        LiveTx(
          walletId: 'w1',
          txid: 'a',
          netSats: 5000,
          stage: TxStage.mempool,
        ),
        LiveTx(
          walletId: 'w2',
          txid: 'b',
          netSats: 7000,
          stage: TxStage.mempool,
        ),
      ],
      const NoticeContext(
        names: {'w1': 'Cold storage', 'w2': 'Spending'},
        unit: AmountUnit.btc,
        masked: false,
        details: true,
      ),
    );
    expect(screen.up.map((n) => n.walletId), unorderedEquals(['w1', 'w2']));

    await tester.tap(find.text('Remove').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove wallet'));
    await tester.pumpAndSettle();
    expect(bridge.wallets.map((w) => w.id), ['w2']);

    expect(screen.up.map((n) => n.walletId), ['w2']);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
