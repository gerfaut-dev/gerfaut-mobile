import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../src/models.dart';
import '../src/state.dart';
import '../theme/tokens.dart';
import 'focus_ring.dart';
import 'toast.dart';

/// The Lucide glyph behind a wallet icon. The names are the core's and
/// Lucide's at once, so the desktop draws the same seven.
IconData walletGlyph(WalletIcon icon) {
  return switch (icon) {
    WalletIcon.wallet => LucideIcons.wallet,
    WalletIcon.key => LucideIcons.key,
    WalletIcon.shield => LucideIcons.shield,
    WalletIcon.mapPin => LucideIcons.mapPin,
    WalletIcon.snowflake => LucideIcons.snowflake,
    WalletIcon.landmark => LucideIcons.landmark,
    WalletIcon.piggyBank => LucideIcons.piggyBank,
  };
}

/// Offers the seven glyphs for [wallet] and stores the one picked: the
/// one way a wallet's icon changes, wherever it is asked from. Every
/// view that wears the glyph is read again with it, the home card and
/// the wallet's own page included, and a saved change is confirmed.
///
/// Nothing is written when the picker is dismissed or the glyph already
/// worn is picked. [onSaving] runs once a new one is on its way;
/// [onFailure] gets what the core said when it refused, for the screen
/// to show where it shows its other errors.
Future<void> changeWalletIcon(
  BuildContext context,
  WalletMeta wallet, {
  VoidCallback? onSaving,
  required void Function(String message) onFailure,
}) async {
  final chosen = await WalletIconPicker.show(context, current: wallet.icon);
  if (chosen == null || chosen == wallet.icon || !context.mounted) return;
  onSaving?.call();
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await container.read(bridgeProvider).setWalletIcon(wallet.id, chosen);
    container.invalidate(walletsProvider);
    container.invalidate(snapshotProvider(wallet.id));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(Toast('Setting saved'));
    }
  } catch (error) {
    if (context.mounted) onFailure('$error');
  }
}

/// Picks the glyph a wallet shows beside its name: the seven icons in a
/// grid, the current one outlined in the accent. Tapping one answers
/// and closes; tapping outside answers nothing.
class WalletIconPicker extends StatelessWidget {
  const WalletIconPicker({super.key, required this.current});

  /// Opens the picker over [context]. Null when it was dismissed.
  static Future<WalletIcon?> show(
    BuildContext context, {
    required WalletIcon current,
  }) {
    return showModalBottomSheet<WalletIcon>(
      context: context,
      builder: (_) => WalletIconPicker(current: current),
    );
  }

  /// A tile is a comfortable target, past the touch target floor.
  static const double tileSize = 56;

  final WalletIcon current;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: GerfautSpacing.md,
        right: GerfautSpacing.md,
        top: GerfautSpacing.md,
        // Past the keyboard, and past the gesture bar: the last row of
        // tiles has to clear both to be tapped.
        bottom:
            media.viewInsets.bottom + media.padding.bottom + GerfautSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Wallet icon', style: tokens.h2),
          const SizedBox(height: GerfautSpacing.md),
          Wrap(
            spacing: GerfautSpacing.sm,
            runSpacing: GerfautSpacing.sm,
            children: [
              for (final icon in WalletIcon.values)
                _IconTile(
                  icon: icon,
                  selected: icon == current,
                  onTap: () => Navigator.of(context).pop(icon),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One choice of the grid. The outline says which one is on, and so
/// does the announced state: an outline is not heard. The tap is on the
/// semantics node itself: with the child's excluded, a screen reader
/// has no other way to activate the tile.
class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final WalletIcon icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: icon.label,
      onTap: onTap,
      excludeSemantics: true,
      child: FocusRing(
        child: InkWell(
          borderRadius: BorderRadius.circular(GerfautRadius.md),
          focusColor: Colors.transparent,
          onTap: onTap,
          child: Container(
            width: WalletIconPicker.tileSize,
            height: WalletIconPicker.tileSize,
            decoration: BoxDecoration(
              color: selected ? tokens.surfaceSunken : tokens.surface,
              borderRadius: BorderRadius.circular(GerfautRadius.md),
              border: Border.all(
                color: selected ? tokens.primary : tokens.border,
                width: selected ? 2 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              walletGlyph(icon),
              size: 24,
              color: selected ? tokens.primary : tokens.text,
            ),
          ),
        ),
      ),
    );
  }
}
