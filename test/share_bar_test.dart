// The bar under the total of the home screen: what it says of each
// wallet, what a finger, a keyboard and a screen reader choose on it, and
// that nothing under it moves meanwhile.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/screens/home.dart';
import 'package:gerfaut/screens/wallet_home.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/state.dart';
import 'package:gerfaut/theme/tokens.dart';
import 'package:gerfaut/widgets/mask_button.dart';
import 'package:gerfaut/widgets/share_bar.dart';
import 'package:gerfaut/widgets/wallet_icon.dart';

import 'fakes.dart';
import 'parity_test.dart' show app;

const _stamp = SyncStamp(
  at: 1755000000,
  tipHeight: 100,
  backend: 'mempool.space',
);

List<WalletMeta> _wallets(List<(String, WalletIcon, int)> held) => [
  for (final (name, icon, sats) in held)
    makeMeta(
      id: name,
      name: name,
      icon: icon,
      totalSats: sats,
      lastSync: _stamp,
    ),
];

final _four = _wallets([
  ('Cold storage', WalletIcon.snowflake, 57599321),
  ('Family vault', WalletIcon.shield, 23699752),
  ('Savings', WalletIcon.piggyBank, 16446807),
  ('Inheritance', WalletIcon.landmark, 13765419),
]);

/// One wallet with nearly everything, and three crumbs.
final _heavy = _wallets([
  ('Cold storage', WalletIcon.snowflake, 115488517),
  ('Phone wallet', WalletIcon.wallet, 2767240),
  ('Savings', WalletIcon.piggyBank, 1443618),
  ('Coffee money', WalletIcon.wallet, 601164),
]);

final _eight = _wallets([
  ('Inheritance', WalletIcon.landmark, 14020911),
  ('Phone wallet', WalletIcon.wallet, 1203377),
  ('Cold storage', WalletIcon.snowflake, 41877260),
  ('Family vault, 2-of-3 with Mum and Dad', WalletIcon.shield, 20954108),
  ('Savings', WalletIcon.piggyBank, 9040032),
  ('Kids’ college fund', WalletIcon.wallet, 15660725),
  ('Coffee money', WalletIcon.wallet, 90410),
  ('Donations', WalletIcon.mapPin, 5011846),
]);

/// Nobody much larger than another: every part is thin.
final _even = _wallets([
  for (var i = 0; i < 10; i++)
    ('Wallet $i', WalletIcon.wallet, 1000000 + (i == 0 ? 1 : 0)),
]);

/// The name of the bar to a screen reader.
const _said = 'Share of each wallet';

final _bar = find.byType(ShareBar);
final _total = find.byKey(const ValueKey('all-wallets'));
final _back = find.byTooltip('Back to all wallets');

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));

Future<FakeBridge> _open(
  WidgetTester tester,
  List<WalletMeta> wallets, {
  double width = 411,
  double height = 914,
  double text = 1,
  bool fiat = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final bridge = FakeBridge(
    wallets: wallets,
    settings: Settings(
      preferences: kPreferences.copyWith(fiat: fiat),
      activeNetwork: kSeenSettings.activeNetwork,
      backends: kSeenSettings.backends,
      appPrefs: kSeenSettings.appPrefs,
    ),
  );
  await tester.pumpWidget(app(bridge));
  await tester.pumpAndSettle();
  return bridge;
}

/// Everything written in [finder], in the order it is laid out.
List<String> _words(WidgetTester tester, Finder finder) => [
  for (final text in tester.widgetList<RichText>(
    find.descendant(of: finder, matching: find.byType(RichText)),
  ))
    if (text.text.toPlainText() case final words
        // An icon is a glyph of a font in the private use area.
        when words.runes.first < 0xE000 || words.runes.first > 0xF8FF)
      words,
];

List<String> _labels(WidgetTester tester) => _words(tester, _bar);

/// The wallet whose name stands in the place of the total; null while
/// the total is there.
String? _chosen(WidgetTester tester) => tester.widget<ShareBar>(_bar).selected;

/// A touch on the bar, [share] of the way along it.
Offset _at(WidgetTester tester, double share) {
  final rect = tester.getRect(_bar);
  return Offset(rect.left + rect.width * share, rect.top + 17);
}

Future<void> _touch(WidgetTester tester, double share) async {
  await tester.tapAt(_at(tester, share));
  await tester.pumpAndSettle();
}

/// Where the bar, the eye and the rows are.
List<Rect> _places(WidgetTester tester) => [
  tester.getRect(_bar),
  tester.getRect(find.byType(MaskButton)),
  for (final row in find.byType(WalletRow).evaluate())
    tester.getRect(find.byWidget(row.widget)),
];

/// The colours the parts of the bar are painted in.
List<Color?> _colors(WidgetTester tester) => [
  for (final part in tester.widgetList<AnimatedContainer>(
    find.descendant(of: _bar, matching: find.byType(AnimatedContainer)),
  ))
    (part.decoration! as BoxDecoration).color,
];

Color? _rowColor(WidgetTester tester, String name) {
  final box = tester.widget<DecoratedBox>(
    find
        .descendant(
          of: find.descendant(
            of: find.ancestor(
              of: find.text(name),
              matching: find.byType(WalletRow),
            ),
            matching: find.byType(AnimatedContainer),
          ),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  return (box.decoration as BoxDecoration).color;
}

void main() {
  // The app's own font: the square letters of the test font are twice as
  // wide, and no label would find the room it has on a phone.
  setUpAll(() async {
    await (FontLoader(GerfautFonts.ui)..addFont(
          rootBundle.load(
            'assets/fonts/instrument-sans/InstrumentSans-Variable.ttf',
          ),
        ))
        .load();
  });

  test('a share is never rounded into a lie', () {
    expect(percentOf(0, 100), '0%');
    expect(percentOf(1, 1000000), '<1%');
    expect(percentOf(1, 100), '1%');
    expect(percentOf(52, 100), '52%');
    expect(percentOf(99, 100), '99%');
    expect(percentOf(999999, 1000000), '>99%');
    expect(percentOf(100, 100), '100%');
    expect(spokenPercentOf(1, 1000000), 'less than 1%');
    expect(spokenPercentOf(999999, 1000000), 'more than 99%');
  });

  group('the bar', () {
    testWidgets('says the share of each wallet, and its name if it fits', (
      tester,
    ) async {
      await _open(tester, _four);
      expect(_labels(tester), ['Cold storage 52%', '21%', '15%', '12%']);
      final tokens = GerfautTokens.light;
      final colors = _colors(tester);
      expect(colors.first, tokens.primary);
      expect(colors.skip(1), everyElement(isNot(tokens.primary)));
    });

    testWidgets('gathers the wallets too small for a label at its end', (
      tester,
    ) async {
      await _open(tester, _heavy);
      expect(_labels(tester), ['Cold storage 96%', '3 others 4%']);

      await tester.pumpWidget(const SizedBox());
      await _open(tester, _eight);
      expect(_labels(tester), [
        '13%',
        'Cold storage 39%',
        '19%',
        '15%',
        '+4 14%',
      ]);
    });

    testWidgets('puts a wallet nobody could see at its end', (tester) async {
      await _open(
        tester,
        _wallets([
          ('Dust', WalletIcon.wallet, 1),
          ('Savings', WalletIcon.piggyBank, 5000),
          ('Vault', WalletIcon.shield, 7000),
        ]),
      );
      expect(_labels(tester), ['Savings 42%', 'Vault 58%', '<1%']);
      // Each label starts with its part.
      final parts = find.descendant(
        of: _bar,
        matching: find.byType(AnimatedContainer),
      );
      final glyphs = find.descendant(
        of: _bar,
        matching: find.byType(WalletGlyph),
      );
      for (var i = 0; i < 2; i++) {
        expect(
          tester.getRect(glyphs.at(i)).left,
          closeTo(tester.getRect(parts.at(i)).left, 0.1),
        );
      }
      // Its part is still wide enough to be seen.
      expect(tester.getSize(parts.last).width, greaterThanOrEqualTo(6));
    });

    testWidgets('names the wallet that holds nearly everything', (
      tester,
    ) async {
      await _open(
        tester,
        _wallets([
          ('Vault', WalletIcon.shield, 10000),
          ('Donations', WalletIcon.mapPin, 67596886),
        ]),
      );
      expect(_labels(tester), ['Donations >99%', '<1%']);
    });

    testWidgets('leaves out a wallet that holds nothing', (tester) async {
      await _open(tester, [
        ..._four.take(2),
        makeMeta(id: 'new', name: 'New', lastSync: _stamp),
      ]);
      expect(_labels(tester), hasLength(2));
    });

    testWidgets('is not there while one wallet holds everything', (
      tester,
    ) async {
      final wallets = [
        _four.first,
        makeMeta(id: 'new', name: 'New', lastSync: _stamp),
      ];
      await _open(tester, wallets);
      expect(_bar, findsNothing);

      // Hidden, being there or not must not tell how the sum is spread.
      _container(tester).read(maskedProvider.notifier).toggle();
      await tester.pumpAndSettle();
      expect(tester.widget<ShareBar>(_bar).shares, isEmpty);
    });

    testWidgets('keeps its place while a wallet is still to be read', (
      tester,
    ) async {
      final bridge = await _open(tester, [
        _four.first,
        makeMeta(id: 'new', name: 'New'),
      ]);
      // The rows stand as far from the figure with it as without.
      double room() =>
          tester.getRect(find.byType(WalletRow).first).top -
          tester.getRect(_bar).top;
      final before = room();
      expect(tester.widget<ShareBar>(_bar).shares, isEmpty);

      bridge.wallets = _four.take(2).toList();
      _container(tester).invalidate(walletsProvider);
      await tester.pumpAndSettle();
      expect(tester.widget<ShareBar>(_bar).shares, hasLength(2));
      expect(room(), before);
    });

    for (final (width, text) in [
      (411.0, 1.0),
      (411.0, 1.6),
      (360.0, 1.0),
      (360.0, 1.6),
      (360.0, 2.0),
    ]) {
      testWidgets('holds in $width at a text size of $text', (tester) async {
        for (final wallets in [_four, _heavy, _eight, _even]) {
          await tester.pumpWidget(const SizedBox());
          await _open(tester, wallets, width: width, text: text);
          final places = _places(tester);
          // Through every wallet, by the keyboard, whatever the bar
          // gathers.
          final steps = <String?>{};
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          for (
            var i = 0;
            i < 20 &&
                Focus.of(
                      tester.element(
                        find.descendant(
                          of: _bar,
                          matching: find.byType(RawGestureDetector),
                        ),
                      ),
                    ).hasPrimaryFocus ==
                    false;
            i++
          ) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          }
          for (var i = 0; i <= wallets.length; i++) {
            steps.add(_chosen(tester));
            expect(tester.takeException(), isNull);
            expect(_places(tester), places);
            // Labels never run into one another, nor out of the bar.
            final bar = tester.getRect(_bar);
            var end = bar.left;
            final labels = [
              for (final label
                  in find
                      .descendant(
                        of: _bar,
                        matching: find.byWidgetPredicate(
                          (w) => w is Positioned && w.top == 22,
                        ),
                      )
                      .evaluate())
                tester.getRect(
                  find
                      .descendant(
                        of: find.byElementPredicate((e) => e == label),
                        matching: find.byType(RichText),
                      )
                      .last,
                ),
            ];
            for (final label in labels) {
              expect(label.left, greaterThanOrEqualTo(end));
              expect(label.right, lessThanOrEqualTo(bar.right + 1));
              end = label.right;
            }
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
            await tester.pumpAndSettle();
          }
          expect(steps, {null, for (final wallet in wallets) wallet.id});
        }
      });
    }
  });

  group('a touch', () {
    testWidgets('shows the wallet in place of the total, and moves nothing', (
      tester,
    ) async {
      await _open(tester, _four);
      final places = _places(tester);
      final figure = tester.getTopLeft(
        find.textContaining('1.11511299', findRichText: true),
      );

      await _touch(tester, 0.8);
      expect(_chosen(tester), 'Savings');
      expect(find.text('ALL WALLETS'), findsNothing);
      expect(find.text('15% of all wallets'), findsOneWidget);
      expect(
        tester.getTopLeft(
          find.descendant(
            of: _total,
            matching: find.textContaining('0.16446807', findRichText: true),
          ),
        ),
        figure,
      );
      // The eye stays, with the way back on its left.
      expect(_places(tester), places);
      expect(
        tester.getRect(_back).right,
        lessThanOrEqualTo(tester.getRect(find.byType(MaskButton)).left),
      );
      // Its part and its row light up, alone.
      final tokens = GerfautTokens.light;
      expect(_colors(tester)[2], tokens.primary);
      expect(_colors(tester).where((c) => c == tokens.primary), hasLength(1));
      expect(_rowColor(tester, 'Family vault')!.a, 0);
    });

    testWidgets('lights up the row of the wallet', (tester) async {
      await _open(tester, _four);
      await _touch(tester, 0.2);
      final rows = tester.widgetList<WalletRow>(find.byType(WalletRow));
      expect([for (final row in rows) row.chosen], [true, false, false, false]);
    });

    testWidgets('on the same part lets go of it', (tester) async {
      await _open(tester, _four);
      await _touch(tester, 0.6);
      expect(_chosen(tester), 'Family vault');
      await _touch(tester, 0.6);
      expect(_chosen(tester), isNull);
      expect(find.text('ALL WALLETS'), findsOneWidget);
    });

    testWidgets('on the cross goes back to all wallets', (tester) async {
      await _open(tester, _four);
      await _touch(tester, 0.6);
      await tester.tap(_back);
      await tester.pumpAndSettle();
      expect(_chosen(tester), isNull);
      expect(_back, findsNothing);
    });

    testWidgets('anywhere else goes back to all wallets', (tester) async {
      await _open(tester, _four);
      for (final elsewhere in [
        tester.getCenter(find.byType(AppBar)),
        // Over the total, and under the last row.
        tester.getTopLeft(_total) + const Offset(100, 20),
        tester.getBottomLeft(find.byType(WalletRow).last) +
            const Offset(100, 40),
      ]) {
        await _touch(tester, 0.6);
        expect(_chosen(tester), 'Family vault');
        await tester.tapAt(elsewhere);
        await tester.pumpAndSettle();
        expect(_chosen(tester), isNull);
      }
    });

    testWidgets('elsewhere to scroll keeps the wallet, down to its lit row', (
      tester,
    ) async {
      await _open(tester, _eight, height: 640);
      await _touch(tester, 0.3);
      await tester.timedDragFrom(
        tester.getCenter(find.byType(WalletRow).first),
        const Offset(3, -80),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(_chosen(tester), 'Cold storage');
    });

    testWidgets('on a row lets go of the wallet and opens that row', (
      tester,
    ) async {
      await _open(tester, _four);
      await _touch(tester, 0.6);
      await tester.tap(find.text('Inheritance'));
      await tester.pumpAndSettle();
      expect(find.byType(WalletHomeScreen), findsOneWidget);
    });

    testWidgets('goes through the small wallets one by one', (tester) async {
      await _open(tester, _heavy);
      await _touch(tester, 0.99);
      expect(_chosen(tester), 'Phone wallet');
      expect(_labels(tester).last, '1 of 3 · Next');
      expect(find.text('2% of all wallets'), findsOneWidget);
      await _touch(tester, 0.99);
      expect(_chosen(tester), 'Savings');
      expect(_labels(tester).last, '2 of 3 · Next');
      await _touch(tester, 0.99);
      expect(_chosen(tester), 'Coffee money');
      expect(_labels(tester).last, '3 of 3');
      expect(find.text('<1% of all wallets'), findsOneWidget);

      // Its own slice lights up, wide enough to be seen.
      final slice = find.descendant(
        of: _bar,
        matching: find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == GerfautTokens.light.primary,
        ),
      );
      expect(tester.getSize(slice).width, greaterThanOrEqualTo(3));
      await _touch(tester, 0.99);
      expect(_chosen(tester), isNull);
    });

    testWidgets('finds every part over 48 by 48 at least', (tester) async {
      await _open(tester, _heavy);
      final rect = tester.getRect(_bar);
      expect(rect.height, greaterThanOrEqualTo(48));
      for (final spot in [
        rect.topRight + const Offset(-47, 1),
        rect.bottomRight + const Offset(-1, -1),
      ]) {
        await tester.tapAt(spot);
        await tester.pumpAndSettle();
        expect(_chosen(tester), 'Phone wallet');
        await tester.tap(_back);
        await tester.pumpAndSettle();
      }
      await tester.tapAt(rect.topRight + const Offset(-50, 1));
      await tester.pumpAndSettle();
      expect(_chosen(tester), 'Cold storage');
    });

    testWidgets('names the wallet, cut before its share is', (tester) async {
      await _open(tester, _eight, width: 360, text: 2);
      final rect = tester.getRect(_bar);
      await tester.tapAt(rect.centerRight - const Offset(5, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final share = tester.getRect(
        find.descendant(of: _total, matching: find.textContaining('%').first),
      );
      expect(share.right, lessThanOrEqualTo(360 - 16));
    });
  });

  group('a finger that moves', () {
    testWidgets('sideways goes from a wallet to the next', (tester) async {
      await _open(tester, _four);
      final finger = await tester.startGesture(_at(tester, 0.2));
      await tester.pump();
      expect(_chosen(tester), 'Cold storage');
      // Not a slide yet.
      await finger.moveBy(const Offset(6, 0));
      await tester.pump();
      expect(_chosen(tester), 'Cold storage');
      final seen = <String?>[];
      for (final share in [0.3, 0.6, 0.8, 0.95, 0.6]) {
        await finger.moveTo(_at(tester, share));
        await tester.pump();
        seen.add(_chosen(tester));
      }
      expect(seen, [
        'Cold storage',
        'Family vault',
        'Savings',
        'Inheritance',
        'Family vault',
      ]);
      // It stays where the finger left it.
      await finger.up();
      await tester.pumpAndSettle();
      expect(_chosen(tester), 'Family vault');
    });

    testWidgets('up or down scrolls the list, and chooses nothing', (
      tester,
    ) async {
      await _open(tester, _eight, height: 640);
      final before = tester.getTopLeft(_bar);
      await tester.timedDragFrom(
        _at(tester, 0.3),
        const Offset(3, -80),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(_bar).dy, lessThan(before.dy - 40));
      expect(_chosen(tester), isNull);

      // With a wallet chosen, it stays the chosen one.
      await _touch(tester, 0.3);
      expect(_chosen(tester), 'Cold storage');
      await tester.timedDragFrom(
        _at(tester, 0.99),
        const Offset(3, 60),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(_chosen(tester), 'Cold storage');
    });

    testWidgets('and is taken by the scroll at once chooses nothing', (
      tester,
    ) async {
      await _open(tester, _eight, height: 640);
      // Down and up the screen before a single frame is drawn.
      final finger = await tester.startGesture(_at(tester, 0.3));
      await finger.moveBy(const Offset(0, -80));
      await finger.up();
      await tester.pumpAndSettle();
      expect(_chosen(tester), isNull);
    });

    testWidgets('and is taken away leaves things as they were', (tester) async {
      await _open(tester, _four);
      await _touch(tester, 0.2);
      final finger = await tester.startGesture(_at(tester, 0.95));
      await tester.pump();
      expect(_chosen(tester), 'Inheritance');
      await finger.cancel();
      await tester.pumpAndSettle();
      expect(_chosen(tester), 'Cold storage');
    });
  });

  group('the chosen wallet', () {
    testWidgets('is let go of when the amounts are hidden', (tester) async {
      await _open(tester, _four);
      await _touch(tester, 0.6);
      final places = _places(tester);
      await tester.tap(find.byType(MaskButton));
      await tester.pumpAndSettle();
      expect(find.text('ALL WALLETS'), findsOneWidget);
      expect(_back, findsNothing);
      expect(_labels(tester), isEmpty);
      expect(_places(tester), places);
      // The blank bar answers nothing.
      await _touch(tester, 0.6);
      expect(_chosen(tester), isNull);

      await tester.tap(find.byType(MaskButton));
      await tester.pumpAndSettle();
      expect(_chosen(tester), isNull);
    });

    testWidgets('is let go of when it empties or goes', (tester) async {
      for (final left in [
        [
          for (final wallet in _four)
            wallet.id == 'Family vault'
                ? makeMeta(id: wallet.id, name: wallet.name, lastSync: _stamp)
                : wallet,
        ],
        [
          for (final wallet in _four)
            if (wallet.id != 'Family vault') wallet,
        ],
      ]) {
        await tester.pumpWidget(const SizedBox());
        final bridge = await _open(tester, _four);
        await _touch(tester, 0.6);
        expect(_chosen(tester), 'Family vault');
        bridge.wallets = left;
        _container(tester).invalidate(walletsProvider);
        await tester.pumpAndSettle();
        expect(_chosen(tester), isNull);

        // Back with its coins, it is not chosen again by itself.
        bridge.wallets = _four;
        _container(tester).invalidate(walletsProvider);
        await tester.pumpAndSettle();
        expect(_chosen(tester), isNull);
      }
    });

    testWidgets('is let go of with its network', (tester) async {
      final bridge = await _open(tester, _four);
      await _touch(tester, 0.6);
      bridge.wallets = [
        makeMeta(
          id: 't1',
          name: 'Test',
          network: Network.testnet4,
          totalSats: 5000,
          lastSync: _stamp,
        ),
        makeMeta(
          id: 't2',
          name: 'Other test',
          network: Network.testnet4,
          totalSats: 5000,
          lastSync: _stamp,
        ),
      ];
      await bridge.setActiveNetwork(Network.testnet4);
      _container(tester)
        ..invalidate(settingsProvider)
        ..invalidate(walletsProvider);
      await tester.pumpAndSettle();
      expect(_chosen(tester), isNull);
      expect(find.text('ALL WALLETS'), findsOneWidget);
    });

    testWidgets('stays through a sync that changes its balance', (
      tester,
    ) async {
      final bridge = await _open(tester, _four);
      await _touch(tester, 0.6);
      bridge.wallets = [
        for (final wallet in _four)
          wallet.id == 'Family vault'
              ? makeMeta(
                  id: wallet.id,
                  name: wallet.name,
                  totalSats: 30000000,
                  lastSync: _stamp,
                )
              : wallet,
      ];
      _container(tester).invalidate(walletsProvider);
      // The bar never goes blank between the wallets and their total.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 1));
        expect(tester.widget<ShareBar>(_bar).shares, hasLength(4));
      }
      await tester.pumpAndSettle();
      expect(_chosen(tester), 'Family vault');
      expect(
        find.descendant(
          of: _total,
          matching: find.textContaining('0.30000000', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows its own value under its amount', (tester) async {
      await _open(tester, _four, fiat: true);
      final places = _places(tester);
      await _touch(tester, 0.8);
      expect(
        find.descendant(of: _total, matching: find.text('€8\u00a0223.40')),
        findsOneWidget,
      );
      expect(_places(tester), places);
    });
  });

  testWidgets('changes at once with animations off', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await _open(tester, _four);
    await tester.tapAt(_at(tester, 0.8));
    await tester.pump();
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_rowColor(tester, 'Savings'), GerfautTokens.light.surfaceSunken);
  });

  testWidgets('wears the colours of the dark theme', (tester) async {
    await _open(tester, _four);
    _container(tester).read(themeProvider.notifier).set(ThemePref.dark);
    await tester.pumpAndSettle();
    expect(_colors(tester).first, GerfautTokens.dark.primary);
    await _touch(tester, 0.8);
    expect(_colors(tester)[2], GerfautTokens.dark.primary);
    expect(_rowColor(tester, 'Savings'), GerfautTokens.dark.surfaceSunken);
  });

  group('a screen reader', () {
    testWidgets('has one stop, which goes from a wallet to the next', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, _heavy);
      SemanticsNode node() => tester.getSemantics(
        find.descendant(of: _bar, matching: find.byType(Semantics)).first,
      );
      void act(SemanticsAction action) =>
          tester.semantics.performAction(find.semantics.byLabel(_said), action);

      expect(node().childrenCount, 0);
      expect(node().value, 'All wallets, 1.20300539 BTC');
      expect(node().increasedValue, 'Cold storage, 96%, 1.15488517 BTC');
      expect(
        node().getSemanticsData().hasAction(SemanticsAction.decrease),
        isFalse,
      );
      final heard = <String>[];
      for (var i = 0; i < 4; i++) {
        act(SemanticsAction.increase);
        await tester.pumpAndSettle();
        heard.add(node().value);
      }
      expect(heard, [
        'Cold storage, 96%, 1.15488517 BTC',
        'Phone wallet, 2%, 0.02767240 BTC',
        'Savings, 1%, 0.01443618 BTC',
        'Coffee money, less than 1%, 0.00601164 BTC',
      ]);
      expect(
        node().getSemanticsData().hasAction(SemanticsAction.increase),
        isFalse,
      );
      // The figure above says whose it is, too.
      expect(
        find.bySemanticsLabel(RegExp('^Coffee money, less than 1% of all')),
        findsOneWidget,
      );
      expect(find.semantics.byLabel(RegExp('^All wallets')), findsNothing);
      act(SemanticsAction.decrease);
      await tester.pumpAndSettle();
      expect(_chosen(tester), 'Savings');
      semantics.dispose();
    });

    testWidgets('hears no share while the amounts are hidden', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, _four);
      _container(tester).read(maskedProvider.notifier).toggle();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('%')), findsNothing);
      expect(find.bySemanticsLabel(_said), findsNothing);
      semantics.dispose();
    });
  });
}
