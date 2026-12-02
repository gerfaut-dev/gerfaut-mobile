// A tap on a transaction notice opens the wallet it names: at once when
// the app is open, after the unlock when it is locked, never under the
// disguise, and never for a wallet the vault does not list on the
// network in use.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/app.dart';
import 'package:gerfaut/screens/calculator.dart';
import 'package:gerfaut/screens/lock_screen.dart';
import 'package:gerfaut/screens/settings.dart';
import 'package:gerfaut/screens/wallet_home.dart';
import 'package:gerfaut/src/disguise.dart';
import 'package:gerfaut/src/lock.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/notifications.dart';
import 'package:gerfaut/src/screen_off.dart';
import 'package:gerfaut/src/state.dart';
import 'package:gerfaut/src/window.dart';

import 'fakes.dart';
import 'menu.dart';

/// The taps the platform would hand over: the one that started the app,
/// and those that come while it runs.
class _Taps implements NotificationTaps {
  _Taps({this.launched});

  final String? launched;
  final StreamController<String> _later = StreamController.broadcast();

  void tap(String wallet) => _later.add(wallet);

  @override
  Future<String?> launchTap() async => launched;

  @override
  Stream<String> get taps => _later.stream;
}

/// The plugin as it answers in an activity a notice started: the same
/// launch details every time it is asked, as Android keeps the intent.
class _LaunchedPlugin implements FlutterLocalNotificationsPlugin {
  _LaunchedPlugin(this.wallet);

  final String wallet;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  T? resolvePlatformSpecificImplementation<
    T extends FlutterLocalNotificationsPlatform
  >() => null;

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => NotificationAppLaunchDetails(
    true,
    notificationResponse: NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: wallet,
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _savings = 'a1b2c3d4-0000-4000-8000-000000000002';

/// A vault with two wallets on mainnet and one on testnet, locked by
/// a PIN when [pin].
FakeBridge _vault({bool pin = false}) {
  final bridge = FakeBridge(
    wallets: [
      makeMeta(),
      makeMeta(id: _savings, name: 'Savings'),
      makeMeta(id: 't1', name: 'Test coins', network: Network.testnet4),
    ],
    settings: const Settings(
      preferences: kPreferences,
      activeNetwork: Network.mainnet,
      backends: {},
      appPrefs: {'onboarding.seen': '1'},
    ),
  );
  if (pin) {
    bridge
      ..lock = const AppLock(kind: LockKind.pin, biometric: false)
      ..lockSecret = '1234';
  }
  return bridge;
}

Future<void> _pump(
  WidgetTester tester,
  FakeBridge bridge,
  _Taps taps, {
  bool disguised = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: noRetry,
      overrides: [
        bridgeProvider.overrideWithValue(bridge),
        biometricGateProvider.overrideWithValue(
          FakeBiometrics(available: false),
        ),
        windowGuardProvider.overrideWithValue(FakeWindowGuard()),
        disguiseServiceProvider.overrideWithValue(
          FakeDisguise(disguised: disguised),
        ),
        screenOffWatchProvider.overrideWithValue(FakeScreenOffWatch()),
        notificationTapsProvider.overrideWithValue(taps),
      ],
      child: const GerfautApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// The wallet whose page is in front, if one is.
String? _walletInFront(WidgetTester tester) {
  final pages = find.byType(WalletHomeScreen);
  if (pages.evaluate().isEmpty) return null;
  return tester.widget<WalletHomeScreen>(pages.last).walletId;
}

NotificationResponse _response(
  String? payload, {
  NotificationResponseType type = NotificationResponseType.selectedNotification,
}) => NotificationResponse(notificationResponseType: type, payload: payload);

void main() {
  group('a tap on a notice', () {
    testWidgets('that started the app opens its wallet', (tester) async {
      await _pump(tester, _vault(), _Taps(launched: _savings));
      expect(_walletInFront(tester), _savings);

      // Back lands on the wallets, as if the user had opened it.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_walletInFront(tester), isNull);
      expect(find.text('Cold storage'), findsOneWidget);
    });

    testWidgets('while the app runs opens its wallet over whatever was '
        'open', (tester) async {
      final taps = _Taps();
      await _pump(tester, _vault(), taps);
      await tester.tap(find.text('Cold storage'));
      await tester.pumpAndSettle();
      expect(_walletInFront(tester), 'w1');

      taps.tap(_savings);
      await tester.pumpAndSettle();
      expect(_walletInFront(tester), _savings);
      // One page, not one stacked on the other.
      expect(find.byType(WalletHomeScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_walletInFront(tester), isNull);
    });

    testWidgets('on a locked app waits for the unlock', (tester) async {
      await _pump(tester, _vault(pin: true), _Taps(launched: _savings));
      expect(find.byType(LockScreen), findsOneWidget);
      expect(_walletInFront(tester), isNull);
      expect(find.text('Savings'), findsNothing);

      await unlockWithPin(tester, '1234');
      expect(_walletInFront(tester), _savings);
    });

    testWidgets('on a wrong PIN still waits, and opens nothing', (
      tester,
    ) async {
      await _pump(tester, _vault(pin: true), _Taps(launched: _savings));
      await unlockWithPin(tester, '9999');
      expect(find.byType(LockScreen), findsOneWidget);
      expect(_walletInFront(tester), isNull);
    });

    testWidgets('under the disguise opens nothing, even once unlocked', (
      tester,
    ) async {
      await _pump(
        tester,
        _vault(pin: true),
        _Taps(launched: _savings),
        disguised: true,
      );
      expect(find.byType(CalculatorScreen), findsOneWidget);

      for (final digit in ['1', '2', '3', '4']) {
        await tester.tap(find.widgetWithText(InkWell, digit));
        await tester.pump();
      }
      await tester.tap(find.bySemanticsLabel('Equals'));
      await tester.pumpAndSettle();

      expect(find.byType(CalculatorScreen), findsNothing);
      expect(find.text('Cold storage'), findsOneWidget);
      expect(_walletInFront(tester), isNull);
    });

    testWidgets('for a wallet removed since opens nothing', (tester) async {
      final taps = _Taps();
      await _pump(tester, _vault(), taps);
      await pickFromMenu(tester, 'Settings');

      taps.tap('a1b2c3d4-0000-4000-8000-00000000dead');
      await tester.pumpAndSettle();
      // Where the user was, untouched.
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(_walletInFront(tester), isNull);
    });

    testWidgets('for a wallet of another network opens nothing', (
      tester,
    ) async {
      await _pump(tester, _vault(), _Taps(launched: 't1'));
      expect(_walletInFront(tester), isNull);
      expect(find.text('Test coins'), findsNothing);
    });
  });

  group('what a response to a notice names', () {
    test('a tap names the wallet in its payload', () {
      expect(tappedWallet(_response(_savings)), _savings);
    });

    test('anything but a tap on the notice names nothing', () {
      for (final type in [
        NotificationResponseType.selectedNotificationAction,
        NotificationResponseType.notificationDismissed,
      ]) {
        expect(tappedWallet(_response(_savings, type: type)), isNull);
      }
    });

    test('a payload not shaped like a wallet id names nothing', () {
      for (final payload in [
        null,
        '',
        '../wallets',
        'w1 w2',
        'x' * 65,
        '--dart-flags=--observe',
      ]) {
        expect(tappedWallet(_response(payload)), isNull, reason: payload);
      }
    });
  });

  test('the tap that started the app is handed out once', () async {
    // A gate built again in the same activity must not open the wallet
    // a second time: the intent still says it.
    final service = LocalNotificationService(_LaunchedPlugin(_savings));
    expect(await service.launchTap(), _savings);
    expect(await service.launchTap(), isNull);
  });
}
