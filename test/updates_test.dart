import 'dart:async' show Completer;
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/app.dart';
import 'package:gerfaut/screens/broadcast.dart';
import 'package:gerfaut/screens/calculator.dart';
import 'package:gerfaut/screens/lock_screen.dart';
import 'package:gerfaut/screens/wallet_home.dart';
import 'package:gerfaut/src/background.dart';
import 'package:gerfaut/src/disguise.dart';
import 'package:gerfaut/src/lock.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/notifications.dart';
import 'package:gerfaut/src/state.dart';
import 'package:gerfaut/src/updates.dart';
import 'package:gerfaut/src/window.dart';
import 'package:gerfaut/theme/tokens.dart';
import 'package:gerfaut/widgets/tap_target.dart';
import 'package:gerfaut/widgets/status_pill.dart';
import 'package:gerfaut/widgets/update_window.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:gerfaut/widgets/setting_switch.dart';

import 'diagnostics_test.dart' show openAbout;
import 'fakes.dart';
import 'notifications_test.dart' show FakeNotifications;

const String _releases = 'https://gerfaut-wallet.com/download#android';
const String _files = 'https://gerfaut-wallet.com/get/android';
const String _candidateFiles =
    'https://gerfaut-wallet.com/get/candidate/android';

/// A vault with one wallet, whose core already knows of [known], a
/// newer release, and finds [finds] when a session asks.
FakeBridge _bridge({
  String? known,
  String? finds = '0.2.0',
  bool due = false,
  Map<String, String> prefs = const {},
}) {
  final bridge = FakeBridge(
    wallets: [makeMeta()],
    settings: Settings(
      preferences: kPreferences,
      activeNetwork: Network.mainnet,
      backends: const {},
      appPrefs: {'onboarding.seen': '1', ...prefs},
    ),
  );
  bridge.updates
    ..available = known
    ..finds = finds
    ..due = due;
  return bridge;
}

/// The background task registered last: true while it is wanted.
bool? _scheduled;

/// One launch of the app. The bridge outlives it, as the vault does.
Future<void> _launch(
  WidgetTester tester,
  FakeBridge bridge, {
  bool disguised = false,
  FakeNotifications? notifications,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: noRetry, // A new scope each time: nothing in memory survives a launch.
      key: UniqueKey(),
      overrides: [
        bridgeProvider.overrideWithValue(bridge),
        disguiseServiceProvider.overrideWithValue(
          FakeDisguise(disguised: disguised),
        ),
        biometricGateProvider.overrideWithValue(
          FakeBiometrics(available: false),
        ),
        windowGuardProvider.overrideWithValue(FakeWindowGuard()),
        abiProvider.overrideWithValue(Abi.androidArm64),
        notificationServiceProvider.overrideWithValue(
          notifications ?? FakeNotifications(),
        ),
        updateSchedulerProvider.overrideWithValue(
          (wanted) async => _scheduled = wanted,
        ),
      ],
      child: const GerfautApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// From the home screen to Settings › About.
Future<void> _toAbout(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('About'),
    200,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(find.text('About'));
  await tester.pumpAndSettle();
}

/// The app goes to the background and comes back, through every state
/// Android goes through.
Future<void> _awayAndBack(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

const String _line = 'Gerfaut 0.2.0 is available';
const List<String> _notes = [
  'Tapsigner and Satscard are recognized',
  'Faster first sync over Electrum',
];
const String _candidate = 'https://gerfaut-wallet.com/candidate/android';
const String _candidateLine = 'Release candidate, for testing.';

/// The switch of the setting named [title].
Finder _switchOf(String title) => find.descendant(
  of: find.widgetWithText(SettingSwitch, title),
  matching: find.byType(GerfautSwitch),
);

void main() {
  test('the version shown is the one pubspec.yaml stamps on the build', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final stamped = RegExp(
      r'^version:\s*([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, stamped);
  });

  group('the beta', () {
    test('every 0.x version is a beta, pre-releases included', () {
      for (final version in [
        '0.1.0',
        '0.1.1',
        '0.2.0',
        '0.99.12',
        '0.2.0-rc.1',
      ]) {
        expect(isBetaVersion(version), isTrue, reason: version);
      }
    });

    test('it stops at 1.0.0', () {
      for (final version in [
        '1.0.0',
        '1.0.0-rc.1',
        '1.2.3',
        '2.0.0',
        '10.0.0',
      ]) {
        expect(isBetaVersion(version), isFalse, reason: version);
      }
    });
  });

  group('the window of a new version', () {
    testWidgets('opens on the launch after the core found one, with what is '
        'new', (tester) async {
      final bridge = _bridge(due: true)
        ..updates.notes = _notes
        ..updates.answer = Completer();
      await _launch(tester, bridge);
      bridge.updates.answer!.complete();
      await tester.pumpAndSettle();
      // The check ran, and what it found waits for the next time.
      expect(bridge.updates.sessions, 1);
      expect(bridge.updates.checks, 1);
      expect(find.text(_line), findsNothing);

      await _launch(tester, bridge);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(_line), findsOneWidget);
      expect(find.text('New in this version'), findsOneWidget);
      for (final note in _notes) {
        expect(find.text(note), findsOneWidget);
      }
      expect(find.textContaining('You are running'), findsNothing);
      expect(find.text(_candidateLine), findsNothing);
    });

    testWidgets('gives the number alone when no list can be trusted', (
      tester,
    ) async {
      await _launch(tester, _bridge(known: '0.2.0'));
      expect(find.text(_line), findsOneWidget);
      expect(find.text('You are running $appVersion.'), findsOneWidget);
      expect(find.text('New in this version'), findsNothing);
      expect(find.text('Download'), findsOneWidget);
    });

    for (final (way, close) in <(String, Future<void> Function(WidgetTester))>[
      ('Later', (tester) => tester.tap(find.text('Later'))),
      ('a touch beside it', (tester) => tester.tapAt(const Offset(5, 5))),
      ('the back gesture', (tester) => tester.binding.handlePopRoute()),
    ]) {
      testWidgets('$way closes it for that version, across launches', (
        tester,
      ) async {
        final bridge = _bridge(known: '0.2.0');
        final shade = FakeNotifications()
          ..updates.add((title: _line, body: '', open: ''));
        await _launch(tester, bridge, notifications: shade);
        expect(find.text(_line), findsOneWidget);

        await close(tester);
        await tester.pumpAndSettle();
        expect(find.text(_line), findsNothing);
        expect(find.text('Cold storage'), findsOneWidget);
        expect(bridge.updates.dismissed, '0.2.0');
        // Its notification has nothing left to say.
        expect(shade.updates, isEmpty);

        await _launch(tester, bridge);
        expect(find.text(_line), findsNothing);

        // The version after it opens it again.
        bridge.updates.available = '0.3.0';
        await _launch(tester, bridge);
        expect(find.text('Gerfaut 0.3.0 is available'), findsOneWidget);
      });
    }

    testWidgets('shows nothing the core does not announce', (tester) async {
      final bridge = _bridge(known: '0.2.0');
      bridge.updates.dismissed = '0.2.0';
      await _launch(tester, bridge);
      expect(find.byType(UpdateWindow), findsOneWidget);
      expect(find.textContaining('is available'), findsNothing);
    });

    testWidgets('offline says nothing', (tester) async {
      final bridge = _bridge(due: true)..updates.offline = true;
      await _launch(tester, bridge);
      await _launch(tester, bridge);
      expect(bridge.updates.checks, 1);
      expect(find.textContaining('is available'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('never over another screen, and there back home', (
      tester,
    ) async {
      final bridge = _bridge();
      await _launch(tester, bridge);
      final home = tester.element(find.byType(UpdateWindow));
      final navigator = Navigator.of(home);
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const BroadcastScreen()),
      );
      await tester.pumpAndSettle();

      // Known by now, and the phone comes back to the app on that page.
      bridge.updates.available = '0.2.0';
      await _awayAndBack(tester);
      expect(find.byType(BroadcastScreen), findsOneWidget);
      expect(find.text(_line), findsNothing);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text(_line), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('never over the lock screen, and there after the unlock', (
      tester,
    ) async {
      final bridge = _bridge(known: '0.2.0')
        ..lock = const AppLock(kind: LockKind.pin, biometric: false)
        ..lockSecret = '1234'
        ..updates.notes = _notes;
      await _launch(tester, bridge);
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.textContaining('is available'), findsNothing);
      // No session is opened from behind the lock either.
      expect(bridge.updates.sessions, 0);

      await unlockWithPin(tester, '1234');
      expect(find.text(_line), findsOneWidget);
      expect(bridge.updates.sessions, 1);

      // The lock takes it down unanswered, and it is back after.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GerfautApp)),
      );
      container.read(lockProvider.notifier).lockNow();
      await tester.pumpAndSettle();
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.text(_notes.first), findsNothing);
      expect(bridge.updates.dismissed, isNull);
      await unlockWithPin(tester, '1234');
      expect(find.text(_line), findsOneWidget);
    });

    testWidgets('taken down for the wallet of a notification, it is not '
        'answered, and is there back home', (tester) async {
      final bridge = _bridge(known: '0.2.0');
      await _launch(tester, bridge);
      expect(find.text(_line), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(GerfautApp)),
      );
      container
          .read(tappedWalletProvider.notifier)
          .put(bridge.wallets.single.id);
      await tester.pumpAndSettle();
      expect(find.byType(WalletHomeScreen), findsOneWidget);
      expect(find.text(_line), findsNothing);
      expect(bridge.updates.dismissed, isNull);

      Navigator.of(tester.element(find.byType(WalletHomeScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.text(_line), findsOneWidget);
    });

    testWidgets('waiting for the home screen, it goes with the check turned '
        'off', (tester) async {
      final bridge = _bridge();
      await _launch(tester, bridge);
      await _toAbout(tester);
      bridge.updates.available = '0.2.0';
      await _awayAndBack(tester);
      await tester.tap(_switchOf('Check automatically'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(GerfautSwitch).first))
          .popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
      expect(find.byType(UpdateWindow), findsOneWidget);
      expect(find.text(_line), findsNothing);
    });

    testWidgets('never while disguised, locked or open', (tester) async {
      final bridge = _bridge(known: '0.2.0', due: true)
        ..lock = const AppLock(kind: LockKind.pin, biometric: false)
        ..lockSecret = '1234';
      await _launch(tester, bridge, disguised: true);
      expect(find.byType(CalculatorScreen), findsOneWidget);
      expect(find.textContaining('Gerfaut'), findsNothing);

      for (final digit in ['1', '2', '3', '4']) {
        await tester.tap(find.widgetWithText(InkWell, digit));
        await tester.pump();
      }
      await tester.tap(find.bySemanticsLabel('Equals'));
      await tester.pumpAndSettle();
      expect(find.text('Cold storage'), findsOneWidget);
      expect(find.textContaining('is available'), findsNothing);
      expect(bridge.updates.sessions, 0);
      expect(bridge.updates.checks, 0);
    });

    testWidgets('Download opens the file this app names, then closes', (
      tester,
    ) async {
      final launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      final bridge = _bridge(known: '0.2.0');
      await _launch(tester, bridge);

      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(launcher.launched, ['$_files/arm64-v8a']);
      expect(find.text(_line), findsNothing);
      expect(bridge.updates.dismissed, '0.2.0');
    });

    for (final notes in [_notes, const <String>[]]) {
      testWidgets('says how to check the file, and stays unanswered, with '
          '${notes.length} lines', (tester) async {
        final launcher = FakeUrlLauncher();
        UrlLauncherPlatform.instance = launcher;
        final bridge = _bridge(known: '0.2.0')..updates.notes = notes;
        await _launch(tester, bridge);

        await tester.tap(find.text('Verify your download'));
        await tester.pumpAndSettle();
        expect(launcher.launched, [
          'https://gerfaut-wallet.com/download#verify',
        ]);
        // Read, then back from the browser: the window is still there.
        await _awayAndBack(tester);
        expect(find.text(_line), findsOneWidget);
        expect(bridge.updates.dismissed, isNull);

        await tester.tap(find.text('Later'));
        await tester.pumpAndSettle();
        expect(find.text(_line), findsNothing);
        expect(bridge.updates.dismissed, '0.2.0');
      });
    }

    testWidgets('stays, with the address, when nothing opened it', (
      tester,
    ) async {
      UrlLauncherPlatform.instance = FakeUrlLauncher()..opens = false;
      final bridge = _bridge(known: '0.2.0');
      await _launch(tester, bridge);

      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(find.text(_line), findsOneWidget);
      expect(find.text('$_files/arm64-v8a'), findsOneWidget);
      expect(bridge.updates.dismissed, isNull);
    });

    testWidgets('a release candidate is named as one, and has its own file', (
      tester,
    ) async {
      final launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      final bridge = _bridge()
        ..updates.candidates = true
        ..updates.candidate = '0.2.0-rc.1';
      await _launch(tester, bridge);
      expect(find.text('Gerfaut 0.2.0-rc.1 is available'), findsOneWidget);
      expect(find.text(_candidateLine), findsOneWidget);

      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(launcher.launched, ['$_candidateFiles/arm64-v8a']);
      expect(bridge.updates.dismissed, '0.2.0-rc.1');
    });

    testWidgets('both buttons and the link are full targets', (tester) async {
      await _launch(tester, _bridge(known: '0.2.0'));
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.text('Verify your download'),
                matching: find.byType(InkWell),
              ),
            )
            .height,
        greaterThanOrEqualTo(GerfautTouch.target),
      );
      for (final label in ['Later', 'Download']) {
        final size = tester.getSize(
          find.ancestor(of: find.text(label), matching: find.byType(TapTarget)),
        );
        expect(
          size.shortestSide,
          greaterThanOrEqualTo(GerfautTouch.target),
          reason: label,
        );
      }
    });

    testWidgets('at a large text size on a narrow phone, the words scroll '
        'and the buttons stay', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final bridge = _bridge(known: '0.2.0')
        ..updates.notes = List.generate(5, (i) => 'Line $i ${'word ' * 14}');
      await _launch(tester, bridge);
      expect(tester.takeException(), isNull);
      expect(find.text('Later').hitTestable(), findsOneWidget);
      expect(find.text('Download').hitTestable(), findsOneWidget);
    });
  });

  group('the notification', () {
    testWidgets('starts on for who gets those of Gerfaut, and the task with '
        'it', (tester) async {
      final bridge = _bridge();
      bridge.settings = Settings(
        preferences: kPreferences.copyWith(notifyNewTx: true),
        activeNetwork: Network.mainnet,
        backends: const {},
        appPrefs: const {'onboarding.seen': '1'},
      );
      await _launch(tester, bridge);
      expect(bridge.updates.notify, isTrue);
      expect(_scheduled, isTrue);
    });

    testWidgets('starts off for everyone else, without asking', (tester) async {
      final bridge = _bridge();
      final shade = FakeNotifications();
      await _launch(tester, bridge, notifications: shade);
      expect(bridge.updates.notify, isFalse);
      expect(_scheduled, isFalse);
      expect(shade.permissionAsks, 0);
    });

    Future<FakeNotifications> run(
      FakeBridge bridge, {
      bool disguised = false,
      bool silenced = false,
    }) async {
      final shade = FakeNotifications()..updateDeliverableNow = !silenced;
      expect(
        await runUpdateCheck(
          bridge: bridge,
          service: shade,
          bootstrap: () async {},
          isDisguised: () async => disguised,
        ),
        isTrue,
      );
      return shade;
    }

    test('the task says a version once, with what is new unfolded', () async {
      final bridge = _bridge(due: true)
        ..updates.notify = true
        ..updates.notes = _notes;
      final shade = await run(bridge);
      expect(bridge.updates.checks, 1);
      expect(shade.updates.single, (
        title: _line,
        body: 'Open Gerfaut to see what is new.',
        open: '• ${_notes[0]}\n• ${_notes[1]}',
      ));
      expect((await run(bridge)).updates, isEmpty);
      // The window is still to open.
      expect(bridge.updates.status.announce, '0.2.0');
    });

    test('a candidate is said as one, folded and unfolded', () async {
      final bridge = _bridge()
        ..updates.notify = true
        ..updates.candidates = true
        ..updates.candidate = '0.2.0-rc.1'
        ..updates.notes = ['One line'];
      final said = (await run(bridge)).updates.single;
      expect(said.body, _candidateLine);
      expect(said.open, '$_candidateLine\n• One line');
    });

    test('turned off, or with the check off, the task asks nothing', () async {
      for (final (notify, automatic) in [(false, true), (true, false)]) {
        final bridge = _bridge(known: '0.2.0', due: true)
          ..updates.notify = notify
          ..updates.automatic = automatic;
        expect((await run(bridge)).updates, isEmpty);
        expect(bridge.updates.sessions, 0);
      }
    });

    test('disguised, the task asks nothing and says nothing', () async {
      final bridge = _bridge(known: '0.2.0', due: true)..updates.notify = true;
      expect((await run(bridge, disguised: true)).updates, isEmpty);
      expect(bridge.updates.sessions, 0);
      expect(bridge.updates.notified, isNull);
    });

    test('a silenced channel leaves it to be said later', () async {
      final bridge = _bridge(known: '0.2.0', due: true)..updates.notify = true;
      expect((await run(bridge, silenced: true)).updates, isEmpty);
      expect(bridge.updates.notified, isNull);
      // Nobody would hear of it: the site is not asked either.
      expect(bridge.updates.sessions, 0);
      expect((await run(bridge)).updates, hasLength(1));
    });
  });

  group('the sessions', () {
    testWidgets('each launch opens one, and the core decides the rest', (
      tester,
    ) async {
      final bridge = _bridge(due: true);
      await _launch(tester, bridge);
      await _launch(tester, bridge);
      expect(bridge.updates.sessions, 2);
      expect(bridge.updates.checks, 1);
    });

    testWidgets('coming back from the background is a session too', (
      tester,
    ) async {
      final bridge = _bridge(due: true)..updates.answer = Completer();
      await _launch(tester, bridge);
      bridge.updates.answer!.complete();
      await tester.pumpAndSettle();
      expect(find.text(_line), findsNothing);

      await _awayAndBack(tester);
      expect(find.text(_line), findsOneWidget);
      expect(bridge.updates.sessions, 2);
    });

    testWidgets('the core asks nothing once turned off', (tester) async {
      final bridge = _bridge(due: true)..updates.automatic = false;
      await _launch(tester, bridge);
      await _launch(tester, bridge);
      expect(bridge.updates.checks, 0);
      expect(find.textContaining('is available'), findsNothing);
    });
  });

  group('the About card', () {
    testWidgets('says what the automatic check does, and turns it off', (
      tester,
    ) async {
      final bridge = _bridge();
      await openAbout(tester, bridge);
      expect(find.text('Check automatically'), findsOneWidget);
      // Two sentences, the most a setting's line may take.
      expect(
        find.text(
          'Asks gerfaut-wallet.com for the latest version at most once '
          'a day, and downloads nothing. '
          'With a server reached through Tor it goes through Tor or not '
          'at all, and '
          'never while the app is disguised.',
        ),
        findsOne,
      );
      expect(
        tester.widget<GerfautSwitch>(_switchOf('Check automatically')).value,
        isTrue,
      );

      await tester.tap(_switchOf('Check automatically'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GerfautSwitch>(_switchOf('Check automatically')).value,
        isFalse,
      );
      expect(bridge.updates.automatic, isFalse);
    });

    testWidgets('the notification asks Android first, and goes with the '
        'check', (tester) async {
      const title = 'Notify me about new versions';
      final bridge = _bridge()..updates.notify = false;
      final shade = FakeNotifications(granted: false);
      await _launch(tester, bridge, notifications: shade);
      await _toAbout(tester);
      expect(tester.widget<GerfautSwitch>(_switchOf(title)).value, isFalse);

      // Refused, it stays off and says why.
      await tester.tap(_switchOf(title));
      await tester.pumpAndSettle();
      expect(shade.permissionAsks, 1);
      expect(bridge.updates.notify, isFalse);
      expect(find.textContaining('off for Gerfaut in the system'), findsOne);

      shade.granted = true;
      await tester.tap(_switchOf(title));
      await tester.pumpAndSettle();
      expect(bridge.updates.notify, isTrue);
      expect(_scheduled, isTrue);
      expect(
        find.textContaining('off for Gerfaut in the system'),
        findsNothing,
      );

      // Allowed, but its own channel silenced: on, and said to be unheard.
      await tester.tap(_switchOf(title));
      await tester.pumpAndSettle();
      shade.updateDeliverableNow = false;
      await tester.tap(_switchOf(title));
      await tester.pumpAndSettle();
      expect(bridge.updates.notify, isTrue);
      expect(find.textContaining('off for Gerfaut in the system'), findsOne);

      // Without the check there is nothing to say: greyed, no task, and
      // nothing left in the shade.
      shade.updates.add((title: _line, body: '', open: ''));
      await tester.tap(_switchOf('Check automatically'));
      await tester.pumpAndSettle();
      final off = tester.widget<GerfautSwitch>(_switchOf(title));
      expect(off.value, isFalse);
      expect(off.onChanged, isNull);
      expect(_scheduled, isFalse);
      expect(shade.updates, isEmpty);
    });

    testWidgets('reads the setting from the core', (tester) async {
      final bridge = _bridge()..updates.automatic = false;
      await openAbout(tester, bridge);
      expect(
        tester.widget<GerfautSwitch>(_switchOf('Check automatically')).value,
        isFalse,
      );
    });

    test('the file is the one for the processor, or the page', () {
      for (final (abi, release, candidate) in [
        (Abi.androidArm64, '$_files/arm64-v8a', '$_candidateFiles/arm64-v8a'),
        (Abi.androidArm, '$_files/armeabi-v7a', '$_candidateFiles/armeabi-v7a'),
        (Abi.androidX64, '$_files/x86_64', '$_candidateFiles/x86_64'),
        // No file is built for it.
        (Abi.androidIA32, _releases, _candidate),
        (Abi.androidRiscv64, _releases, _candidate),
      ]) {
        String address({required bool isCandidate}) =>
            downloadAddress(isCandidate: isCandidate, abi: abi).toString();
        expect(address(isCandidate: false), release, reason: '$abi');
        expect(address(isCandidate: true), candidate, reason: '$abi');
      }
    });

    testWidgets('its own button downloads the file and opens nothing else', (
      tester,
    ) async {
      final launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      final bridge = _bridge();
      await openAbout(tester, bridge);

      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(bridge.updates.checks, 1);
      expect(find.text('Gerfaut 0.2.0 is available.'), findsOneWidget);
      expect(find.text('You are up to date.'), findsNothing);
      await tester.tap(find.text('Get 0.2.0'));
      await tester.pumpAndSettle();
      expect(launcher.launched, ['$_files/arm64-v8a']);
    });

    testWidgets('release candidates are off until asked for, and asking '
        'sends nothing', (tester) async {
      final launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      final bridge = _bridge()..updates.candidate = '9.0.0-rc.1';
      await openAbout(tester, bridge);
      const title = 'Include release candidates';
      expect(
        find.text(
          'Also offers test versions, published before a release. '
          'They can have bugs.',
        ),
        findsOneWidget,
      );
      expect(tester.widget<GerfautSwitch>(_switchOf(title)).value, isFalse);
      expect(find.textContaining('9.0.0-rc.1'), findsNothing);

      await tester.tap(_switchOf(title));
      await tester.pumpAndSettle();
      expect(tester.widget<GerfautSwitch>(_switchOf(title)).value, isTrue);
      expect(bridge.updates.candidates, isTrue);
      // The other setting is left as it was, and the site asked nothing.
      expect(bridge.updates.automatic, isTrue);
      expect(bridge.updates.checks, 0);
      expect(bridge.updates.sessions, 0);
      expect(
        find.text('Gerfaut 9.0.0-rc.1 is available. $_candidateLine'),
        findsOneWidget,
      );
      await tester.tap(find.text('Get 9.0.0-rc.1'));
      await tester.pumpAndSettle();
      expect(launcher.launched, ['$_candidateFiles/arm64-v8a']);

      await tester.tap(_switchOf(title));
      await tester.pumpAndSettle();
      expect(find.textContaining('9.0.0-rc.1'), findsNothing);
    });

    testWidgets('turned off after a check, the release takes its place', (
      tester,
    ) async {
      final launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      final bridge = _bridge()
        ..updates.candidates = true
        ..updates.candidate = '0.3.0-rc.1';
      await openAbout(tester, bridge);
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('Get 0.3.0-rc.1'), findsOneWidget);

      await tester.tap(_switchOf('Include release candidates'));
      await tester.pumpAndSettle();
      expect(find.text('Gerfaut 0.2.0 is available.'), findsOneWidget);
      await tester.tap(find.text('Get 0.2.0'));
      await tester.pumpAndSettle();
      expect(launcher.launched, ['$_files/arm64-v8a']);
    });

    testWidgets('a 0.x version is marked Beta, with a way to report a '
        'problem', (tester) async {
      final launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      await openAbout(tester, _bridge());

      final beta = isBetaVersion(appVersion);
      final pill = find.widgetWithText(StatusPill, 'Beta');
      expect(pill, beta ? findsOneWidget : findsNothing);
      expect(
        find.text(
          'This is a public beta. Check addresses and amounts on your '
          'signing device, and report anything that looks wrong.',
        ),
        beta ? findsOneWidget : findsNothing,
      );
      if (!beta) {
        expect(find.text('Report a problem'), findsNothing);
        return;
      }
      expect(tester.widget<StatusPill>(pill).tone, PillTone.pending);
      // On the line of the version, after it.
      expect(
        tester.getCenter(pill).dy,
        moreOrLessEquals(
          tester.getCenter(find.text('Gerfaut $appVersion')).dy,
          epsilon: 2,
        ),
      );

      await tester.tap(find.text('Report a problem'));
      await tester.pumpAndSettle();
      expect(launcher.launched, ['https://gerfaut-wallet.com/issues/android']);
    });

    testWidgets('opens the privacy policy on the site', (tester) async {
      final launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      await openAbout(tester, _bridge());

      await tester.tap(find.text('Privacy policy'));
      await tester.pumpAndSettle();
      expect(launcher.launched, ['https://gerfaut-wallet.com/privacy']);
    });

    testWidgets('a Tor that is down is said as such, not as an outage', (
      tester,
    ) async {
      final bridge = _bridge()..updates.torDown = true;
      await openAbout(tester, bridge);
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(bridge.updates.checks, 0);
      expect(find.textContaining('Tor could not be reached'), findsOne);
      expect(find.textContaining('Could not check for updates'), findsNothing);

      // A check that goes out takes the line away.
      bridge.updates
        ..torDown = false
        ..finds = null;
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('You are up to date.'), findsOneWidget);
      expect(find.textContaining('Tor could not be reached'), findsNothing);
    });

    testWidgets('says so when the daily check found Tor down', (tester) async {
      final bridge = _bridge()..updates.torUnavailable = true;
      await openAbout(tester, bridge);
      expect(find.textContaining('Tor could not be reached'), findsOne);
    });

    testWidgets('nothing newer reads as up to date, no answer as an outage', (
      tester,
    ) async {
      final bridge = _bridge(finds: null);
      await openAbout(tester, bridge);
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('You are up to date.'), findsOneWidget);

      bridge.updates.offline = true;
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not check for updates. Try again later.'),
        findsOneWidget,
      );
    });
  });
}
