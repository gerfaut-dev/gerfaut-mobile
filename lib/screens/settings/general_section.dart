import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../src/format.dart';
import '../../src/models.dart';
import '../../src/state.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/choice_group.dart';
import '../../widgets/facts.dart';
import '../../widgets/notice.dart';
import '../../widgets/section_card.dart';
import '../../widgets/select_field.dart';
import '../../widgets/setting_switch.dart';

/// The General section: how amounts are shown, and which theme the app
/// wears. Two cards, Display and Appearance.
class GeneralSection extends ConsumerWidget {
  const GeneralSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final currency = ref.watch(fiatCurrencyProvider);
    // What is on offer, in the core's order.
    final table = ref.watch(priceTableProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          icon: LucideIcons.coins,
          title: 'Display',
          children: [
            FieldLabel('Unit', tokens: tokens),
            const SizedBox(height: GerfautSpacing.xs),
            Text(
              'Applies to every amount in the app.',
              style: tokens.bodySmall.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: GerfautSpacing.sm),
            ChoiceGroup<AmountUnit>(
              label: 'Unit',
              value: ref.watch(unitProvider),
              options: [
                for (final unit in AmountUnit.values)
                  ChoiceOption(value: unit, label: unit.label),
              ],
              onChanged: (unit) => ref.read(unitProvider.notifier).set(unit),
            ),
            const SizedBox(height: GerfautSpacing.md),
            SettingSwitch(
              title: 'Fiat value',
              hint: 'Shows the fiat value next to every amount.',
              value: ref.watch(fiatEnabledProvider),
              onChanged: (value) =>
                  ref.read(fiatEnabledProvider.notifier).set(value),
            ),
            // Both there while the fiat value is off: the price widget
            // follows the currency, and asks the same sources.
            const SizedBox(height: GerfautSpacing.md),
            FieldLabel('Currency', tokens: tokens),
            const SizedBox(height: GerfautSpacing.sm),
            _CurrencyField(
              table: table,
              selected: currency,
              onChanged: (currency) =>
                  ref.read(fiatCurrencyProvider.notifier).set(currency),
            ),
            if (table != null) ...[
              const SizedBox(height: GerfautSpacing.md),
              FieldLabel('Price source', tokens: tokens),
              const SizedBox(height: GerfautSpacing.xs),
              Text(
                _sourceText(table, table.entryOf(currency)),
                style: tokens.bodySmall.copyWith(color: tokens.textMuted),
              ),
            ],
            if (ref.watch(fiatEnabledProvider)) ...[
              const SizedBox(height: GerfautSpacing.sm),
              _RatePreview(tokens: tokens),
            ],
          ],
        ),
        SectionCard(
          icon: LucideIcons.sunMoon,
          title: 'Appearance',
          children: [
            FieldLabel('Theme', tokens: tokens),
            const SizedBox(height: GerfautSpacing.sm),
            ChoiceGroup<ThemePref>(
              label: 'Theme',
              value: ref.watch(themeProvider),
              options: [
                for (final pref in ThemePref.values)
                  ChoiceOption(
                    value: pref,
                    label: pref.label,
                    icon: _themeIcons[pref],
                  ),
              ],
              onChanged: (pref) => ref.read(themeProvider.notifier).set(pref),
            ),
          ],
        ),
      ],
    );
  }
}

/// Glyph shown before each theme option; the label stays the semantic
/// text.
const Map<ThemePref, IconData> _themeIcons = {
  ThemePref.light: LucideIcons.sun,
  ThemePref.dark: LucideIcons.moon,
  ThemePref.system: LucideIcons.monitor,
};

/// Who gives the price, in the order they are asked, and for a currency
/// they do not quote who gives its exchange rate: whoever is named here
/// is who a request goes to.
String _sourceText(PriceTable table, CurrencyEntry? chosen) {
  final sources = table.sources.map((entry) => entry.label).join(', then ');
  final asked = '$sources if it does not answer.';
  if (chosen == null || !chosen.converted) return asked;
  return '$asked ${chosen.currency.code} is converted from US dollars at '
      'the daily rate from ${table.ratesLabel}.';
}

/// The display currency, every one the core lists.
class _CurrencyField extends StatelessWidget {
  const _CurrencyField({
    required this.table,
    required this.selected,
    required this.onChanged,
  });

  /// Null until the core answered.
  final PriceTable? table;
  final FiatCurrency selected;
  final ValueChanged<FiatCurrency> onChanged;

  @override
  Widget build(BuildContext context) {
    return GerfautSelect<FiatCurrency>.items(
      label: 'Display currency',
      value: selected,
      items: [
        for (final entry in table?.currencies ?? const <CurrencyEntry>[])
          // The ISO code, then its name so thirty codes stay readable.
          GerfautSelectItem(
            value: entry.currency,
            title: entry.currency.code,
            subtitle: entry.name,
          ),
      ],
      onChanged: onChanged,
    );
  }
}

/// The price under its sources: the rate and its age, and, once they
/// keep failing, a note that says why and what happens to the amounts
/// meanwhile.
class _RatePreview extends ConsumerStatefulWidget {
  const _RatePreview({required this.tokens});

  final GerfautTokens tokens;

  @override
  ConsumerState<_RatePreview> createState() => _RatePreviewState();
}

class _RatePreviewState extends ConsumerState<_RatePreview> {
  bool _trying = false;

  Future<void> _retry() async {
    setState(() => _trying = true);
    try {
      await ref.read(priceProvider.notifier).retry();
    } finally {
      if (mounted) setState(() => _trying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final price = ref.watch(priceProvider);
    // The age of a kept quote and the wait of a rate limit both move
    // with the clock.
    ref.watch(relativeClockProvider);
    // A failure of the bridge itself vouches for no reading: said as
    // the wait for one, which the next minute asks again.
    final reading = price.hasError ? null : price.value;
    // In the currency chosen, like the amounts: while a new one is
    // asked for, the reading in hand is still the old one's.
    final chosen = ref.watch(fiatCurrencyProvider);
    final quote = reading?.quote?.currency == chosen ? reading?.quote : null;
    final trouble = reading?.trouble;
    final Widget? rate = quote == null
        ? null
        : Text(
            '1 BTC = ${formatFiatPrice(quote.rate, quote.currency)} · '
            'updated ${relativeTime(quote.at)}',
            style: tokens.figureOf(color: tokens.textMuted),
          );
    // A single failure is not said: the next ask usually mends it.
    if (trouble == null || !trouble.lasting) {
      return rate ??
          Text(
            'Fetching the current price…',
            style: tokens.bodySmall.copyWith(color: tokens.textMuted),
          );
    }
    final note = GerfautNotice(
      tone: NoticeTone.info,
      message: _troubleText(trouble, kept: quote != null),
      // When they asked for the wait, a button would send nothing.
      action: !trouble.retry
          ? null
          : SecondaryButton(
              label: _trying ? 'Trying…' : 'Try again',
              // Busy, not off: it keeps its fill and its focus, and a
              // press while it runs does nothing.
              busy: _trying,
              onPressed: _retry,
            ),
      actionsBelow: true,
    );
    if (rate == null) return note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(alignment: AlignmentDirectional.centerStart, child: rate),
        const SizedBox(height: GerfautSpacing.sm),
        note,
      ],
    );
  }
}

/// What the note says of a lasting [trouble]: what is wrong, what the
/// amounts do meanwhile, and what comes next. Without an exchange rate
/// the price sources may well answer: they are not the ones blamed.
String _troubleText(PriceTrouble trouble, {required bool kept}) {
  final (what, until) = switch ((trouble.kind, trouble.lacks)) {
    (TroubleKind.tor, _) => (
      'Tor is not available, so no price was asked.',
      'until Tor is back.',
    ),
    (TroubleKind.rateLimited, Lacking.price) => (
      'The price sources are limiting requests from this connection.',
      'until one answers.',
    ),
    (TroubleKind.unreachable, Lacking.price) => (
      'The price sources are not answering.',
      'until one answers.',
    ),
    (TroubleKind.refused, Lacking.price) => (
      'The price sources refused the request.',
      'until one answers.',
    ),
    (TroubleKind.rateLimited, Lacking.exchangeRate) => (
      'The exchange rate source is limiting requests from this connection.',
      'until it answers.',
    ),
    (TroubleKind.unreachable, Lacking.exchangeRate) => (
      'The exchange rate source is not answering.',
      'until it answers.',
    ),
    (TroubleKind.refused, Lacking.exchangeRate) => (
      'The exchange rate source refused the request.',
      'until it answers.',
    ),
  };
  final meanwhile = kept
      ? 'Amounts use the last price $until'
      : 'Amounts show without fiat $until';
  if (trouble.retry) return '$what $meanwhile';
  final nowSecs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final wait = trouble.nextTry - nowSecs;
  final next = wait < 60 ? 'in a minute' : 'in ${(wait + 59) ~/ 60} min';
  return '$what $meanwhile Gerfaut asks again $next.';
}
