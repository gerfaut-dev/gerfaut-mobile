import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../src/format.dart';
import '../src/models.dart';
import '../src/state.dart';
import '../theme/tokens.dart';
import '../widgets/amounts.dart';
import '../widgets/fitted_text.dart';
import '../widgets/icon_chip.dart';
import '../widgets/list_row.dart';
import '../widgets/status_pill.dart';

// The rows of a wallet's Transactions and UTXOs tabs. On both, the state
// glyph sits at a fixed place measured from the row's leading edge,
// never beside a figure whose width moves, so the glyphs of a whole list
// fall on one vertical line.

/// The state glyph's own box: the 14 dp glyph centred in 16.
const double _glyphBox = 16;

/// The amount as said: unsigned when it comes in, signed when it goes,
/// and never the figure while amounts are hidden.
String _spokenAmount(WidgetRef ref, int sats) {
  if (ref.watch(maskedProvider)) return maskedSpoken;
  final unit = ref.watch(unitProvider);
  return sats >= 0 ? formatAmount(sats, unit) : formatAmountSigned(sats, unit);
}

/// The state glyph in its fixed box.
class _Glyph extends StatelessWidget {
  const _Glyph({required this.status, required this.confirmations});

  final TxStatus status;
  final int confirmations;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: _glyphBox,
    child: Center(
      child: StatusGlyph(status: status, confirmations: confirmations),
    ),
  );
}

/// One transaction: direction chip, state glyph, when, amount, chevron.
class TxRow extends ConsumerWidget {
  const TxRow({
    super.key,
    required this.tx,
    required this.network,
    required this.onOpen,
  });

  final TxSummary tx;
  final Network network;
  final VoidCallback onOpen;

  /// Where a row's text starts, past the chip: the separator's indent.
  static const double textStart =
      GerfautSpacing.md + IconChip.side + GerfautSpacing.sm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final incoming = tx.netSats >= 0;
    final pending = !tx.status.confirmed;
    final timestamp = tx.status.confirmed ? tx.status.timestamp : null;
    final sentence = [
      incoming ? 'Received' : 'Sent',
      _spokenAmount(ref, tx.netSats),
      spokenStatus(tx.status, confirmations: tx.confirmations),
      if (timestamp != null) formatTimestamp(timestamp),
    ].join(', ');
    return ListRow(
      label: sentence,
      onTap: onOpen,
      child: Row(
        children: [
          // The direction is the arrow, the sign and the colour on
          // screen; the sentence says it to a screen reader.
          IconChip(
            icon: incoming
                ? LucideIcons.arrowDownLeft
                : LucideIcons.arrowUpRight,
            ink: incoming && !pending ? tokens.confirmed : tokens.textMuted,
            fill: incoming && !pending
                ? tokens.confirmedChip
                : tokens.surfaceSunken,
          ),
          const SizedBox(width: GerfautSpacing.sm),
          // Right after the chip, whose width is fixed: the glyph never
          // moves with the date or the amount.
          _Glyph(status: tx.status, confirmations: tx.confirmations),
          const SizedBox(width: 6),
          Expanded(child: _TxWhen(tx: tx)),
          const SizedBox(width: GerfautSpacing.sm),
          ListAmount(sats: tx.netSats, network: network, pending: pending),
          const SizedBox(width: 2),
          const ListRowChevron(),
        ],
      ),
    );
  }
}

/// What names a transaction in its row: when it was mined, or its txid
/// until it is. Neither is ever cut at the end. A date too long for the
/// row — a narrow phone, a large text size — puts its hour on a second
/// line, and a txid drops characters from its middle. Past that, what
/// is left scales down.
class _TxWhen extends StatelessWidget {
  const _TxWhen({required this.tx});

  final TxSummary tx;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final scaler = MediaQuery.textScalerOf(context);
    final timestamp = tx.status.confirmed ? tx.status.timestamp : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (timestamp == null) {
          final style = tokens.data.copyWith(color: tokens.textMuted);
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              fitMiddle(
                tx.txid,
                constraints.maxWidth,
                style,
                scaler,
                head: 8,
                tail: 8,
              ),
              style: style,
              maxLines: 1,
              softWrap: false,
            ),
          );
        }
        final style = tokens.figureOf(size: 13);
        final whole = formatTimestamp(timestamp);
        if (fitsLine(whole, constraints.maxWidth, style, scaler)) {
          return Text(whole, style: style, maxLines: 1, softWrap: false);
        }
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatDate(timestamp),
                style: style,
                maxLines: 1,
                softWrap: false,
              ),
              Text(
                formatClock(timestamp),
                style: style.copyWith(color: tokens.textMuted),
                maxLines: 1,
                softWrap: false,
              ),
            ],
          ),
        );
      },
    );
  }
}
