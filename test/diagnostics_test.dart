import 'dart:async';

import 'package:flutter/material.dart' hide LockState;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/app.dart' show themeFrom;
import 'package:gerfaut/screens/settings.dart';
import 'package:gerfaut/screens/settings/diagnostics_dialog.dart';
import 'package:gerfaut/src/bridge.dart';
import 'package:gerfaut/src/diagnostics.dart';
import 'package:gerfaut/src/disguise.dart';
import 'package:gerfaut/src/lock.dart';
import 'package:gerfaut/src/models.dart' hide LockState;
import 'package:gerfaut/src/state.dart';
import 'package:gerfaut/src/updates.dart' show appVersion;
import 'package:gerfaut/theme/tokens.dart';
import 'package:gerfaut/widgets/buttons.dart';
import 'package:gerfaut/widgets/toast.dart';

import 'fakes.dart';

/// A text the size of a real one, with lines longer than a phone.
const String _text =
    'Gerfaut diagnostics\n'
    'App: 0.1.0 (android)\n'
    'Core: 0.1.0\n'
    'System: Android 14 (API 34)\n'
    'Architecture: aarch64\n'
    'Language: fr\n'
    'Network: mainnet\n'
    'Connection: public server\n'
    'Tor: off, mode auto\n'
    'Wallets: 2\n'
    'Wallet 1: segwit, single key, synced under an hour ago\n'
    'Wallet 2: witness script, multisig, sync failed (sync), last synced '
    '2 h ago\n'
    'Recent errors: 1\n'
    'Error 1: chain/backend_unavailable, under an hour ago';

FakeBridge _bridge() => FakeBridge(
  wallets: [makeMeta()],
  settings: Settings(
    preferences: kPreferences,
    activeNetwork: Network.mainnet,
    backends: const {},
    appPrefs: const {'onboarding.seen': '1'},
  ),
);

/// A lock that is down: the lock screen stands in front of everything.
class _Locked extends LockController {
  @override
  LockState build() => const LockState(locked: true, loaded: true);
}

void main() {
  final copied = <String>[];

  setUp(() {
    copied.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> openAbout(
    WidgetTester tester,
    FakeBridge bridge, {
    Size size = const Size(800, 2400),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        retry: noRetry,
        overrides: [
          bridgeProvider.overrideWithValue(bridge),
          disguiseServiceProvider.overrideWithValue(FakeDisguise()),
        ],
        child: MaterialApp(
          theme: themeFrom(GerfautTokens.light, Brightness.light),
          home: const SettingsScreen(section: SettingsSection.about),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDiagnostics(WidgetTester tester) async {
    await tester.dragUntilVisible(
      find.text('Copy diagnostics').hitTestable(),
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy diagnostics'));
    await tester.pumpAndSettle();
  }

  group('the context', () {
    test('holds the version and the locale, and nothing more', () {
      expect(diagnosticContext(locale: 'fr_FR').toJson(), {
        'app_version': appVersion,
        'language': 'fr_FR',
      });
    });

    testWidgets('is all the dialog sends the core', (tester) async {
      final bridge = _bridge();
      await openAbout(tester, bridge);
      await openDiagnostics(tester);

      final sent = bridge.diagnosticContexts.single;
      expect(sent.keys.toSet(), {'app_version', 'language'});
      expect(sent['app_version'], appVersion);
      expect(sent['language'], isA<String>());
    });
  });

  group('the dialog', () {
    testWidgets('shows the exact text in mono, and Copy writes exactly it', (
      tester,
    ) async {
      final bridge = _bridge()..onDiagnostic = () => const Diagnostic(_text);
      await openAbout(tester, bridge);
      // Beside Report a problem while it is there; it stays after.
      expect(
        find.widgetWithText(SecondaryButton, 'Copy diagnostics'),
        findsOneWidget,
      );
      await openDiagnostics(tester);

      expect(find.text('Diagnostics'), findsOneWidget);
      expect(
        find.text('Nothing is sent. Paste it into your report.'),
        findsOneWidget,
      );
      final shown = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(shown.data, _text);
      expect(shown.style?.fontFamily, GerfautTokens.light.data.fontFamily);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Copy'));
      await tester.pump();
      expect(copied, [_text]);
      expect(find.widgetWithText(ToastView, 'Copied'), findsOneWidget);

      await tester.tap(find.widgetWithText(SecondaryButton, 'Close'));
      await tester.pumpAndSettle(toastDuration);
      expect(find.byType(DiagnosticsDialog), findsNothing);
      expect(copied, [_text], reason: 'closing copies nothing');
    });

    testWidgets('says when the clipboard refused the copy', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              throw PlatformException(code: 'refused');
            }
            return null;
          });
      final bridge = _bridge()..onDiagnostic = () => const Diagnostic(_text);
      await openAbout(tester, bridge);
      await openDiagnostics(tester);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Copy'));
      await tester.pump();

      expect(
        find.text('Not copied: select the text and copy it yourself.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(ToastView, 'Copied'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('says it is loading, then why it failed, and tries again', (
      tester,
    ) async {
      var answer = Completer<Diagnostic>();
      final bridge = _bridge()..onDiagnostic = () => answer.future;
      await openAbout(tester, bridge);
      await tester.ensureVisible(find.text('Copy diagnostics'));
      await tester.tap(find.text('Copy diagnostics'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Loading…'), findsOneWidget);
      expect(
        tester
            .widget<PrimaryButton>(find.widgetWithText(PrimaryButton, 'Copy'))
            .onPressed,
        isNull,
        reason: 'nothing to copy yet',
      );

      answer.completeError(
        const BridgeException('not_initialized', 'call init_manager first'),
      );
      await tester.pumpAndSettle();
      expect(find.text('The diagnostics could not be loaded.'), findsOneWidget);
      // The core's words are no part of the diagnostics.
      expect(find.textContaining('init_manager'), findsNothing);
      expect(find.byType(SelectableText), findsNothing);
      expect(
        tester
            .widget<PrimaryButton>(find.widgetWithText(PrimaryButton, 'Copy'))
            .onPressed,
        isNull,
      );

      answer = Completer<Diagnostic>()..complete(const Diagnostic(_text));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(bridge.diagnosticContexts, hasLength(2));
      expect(
        tester.widget<SelectableText>(find.byType(SelectableText)).data,
        _text,
      );
    });

    testWidgets('reads to a screen reader, and fits a phone at a large '
        'text size', (tester) async {
      final semantics = tester.ensureSemantics();
      final bridge = _bridge()..onDiagnostic = () => const Diagnostic(_text);
      await openAbout(tester, bridge, size: const Size(360, 640), textScale: 2);
      expect(find.bySemanticsLabel(RegExp('Copy diagnostics')), findsOneWidget);
      await openDiagnostics(tester);
      expect(tester.takeException(), isNull, reason: 'nothing overflows');

      // The whole text is there to hear, and the actions are buttons.
      final read = tester.getSemantics(find.byType(EditableText));
      expect('${read.label}${read.value}', contains('Error 1: chain/'));
      for (final label in ['Copy', 'Close']) {
        expect(
          tester.getSemantics(find.text(label)),
          isSemantics(label: label, isButton: true),
          reason: label,
        );
      }
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('asks nothing while the app is locked', (tester) async {
      final bridge = _bridge();
      await tester.pumpWidget(
        ProviderScope(
          retry: noRetry,
          overrides: [
            bridgeProvider.overrideWithValue(bridge),
            disguiseServiceProvider.overrideWithValue(FakeDisguise()),
            lockProvider.overrideWith(_Locked.new),
          ],
          child: MaterialApp(
            theme: themeFrom(GerfautTokens.light, Brightness.light),
            home: const Scaffold(body: DiagnosticsDialog()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(bridge.diagnosticContexts, isEmpty);
      expect(find.byType(SelectableText), findsNothing);
    });
  });
}
