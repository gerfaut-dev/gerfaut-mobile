import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../src/models.dart';
import '../src/sentence.dart';
import '../src/state.dart';
import '../theme/tokens.dart';
import 'status_pill.dart';

/// What a failed Tor holds back. The core says failed only while the
/// server has to be reached through Tor, and then refuses each of these
/// rather than send it directly.
const String nothingWithoutTor =
    'No sync, broadcast, price or update check goes out without Tor.';

/// What the connections do now, in a sentence: the Tor card shows it,
/// and the pill says it after its label to a screen reader, from the
/// same answer of the core, so the two never tell different stories.
String torActivityDetail(TorActivity activity) {
  return switch (activity) {
    TorOff() => 'Your server is reached directly, without Tor.',
    TorStandby() => 'Tor starts with the next sync.',
    TorConnecting() => 'Connections to your server wait for Tor.',
    TorOn(via: TorVia.embedded) => 'Connections go through the built-in Tor.',
    TorOn() => 'Connections go through the Tor app on this phone.',
    TorFailed(:final error) => '${sentence(error)} $nothingWithoutTor',
  };
}

/// What the Tor pill says: a short label for the bar, and the sentence
/// behind it for a screen reader.
({String label, String spoken}) _torWords(TorActivity activity) {
  final label = switch (activity) {
    TorOff() => 'Tor off',
    TorStandby() => 'Tor not started',
    TorConnecting(:final percent) => percent == null ? 'Tor…' : 'Tor $percent%',
    TorOn() => 'Tor on',
    TorFailed() => 'Tor failed',
  };
  return (
    label: label,
    // The bar's "Tor 40%" is not a sentence to hear.
    spoken: switch (activity) {
      TorConnecting(percent: null) => 'Connecting to Tor.',
      TorConnecting(:final percent) => 'Connecting to Tor, $percent percent.',
      _ => '$label. ${torActivityDetail(activity)}',
    },
  );
}

/// One shape per state, as on the desktop: the shield checked while Tor
/// carries the connections, struck through when it carries none, bare
/// while it waits for a sync, the loader while it connects, marked when
/// it failed. Amber, not red, for the failure: red is the chain's.
({PillTone tone, IconData icon}) _torMark(TorActivity activity) {
  return switch (activity) {
    TorOn() => (tone: PillTone.confirmed, icon: LucideIcons.shieldCheck),
    TorOff() => (tone: PillTone.neutral, icon: LucideIcons.shieldOff),
    TorStandby() => (tone: PillTone.neutral, icon: LucideIcons.shield),
    TorConnecting() => (tone: PillTone.pending, icon: LucideIcons.loaderCircle),
    TorFailed() => (tone: PillTone.pending, icon: LucideIcons.shieldAlert),
  };
}

/// Whether the connections go through Tor right now, read from the
/// core's transport, never from the settings: a status pill in the
/// home bar, after the network badge. A tap opens the Tor card, in
/// Settings › Network. Nothing until the first answer: a guess would be
/// the one thing this pill must never show.
class TorPill extends ConsumerWidget {
  const TorPill({super.key, required this.onOpen});

  /// Opens the Tor settings.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(torActivityProvider).value;
    if (activity == null) return const SizedBox.shrink();
    final words = _torWords(activity);
    final mark = _torMark(activity);
    return Semantics(
      button: true,
      label: words.spoken,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('tor-${activity.runtimeType}'),
        onTap: onOpen,
        borderRadius: BorderRadius.circular(GerfautRadius.full),
        // The pill is small; the target is the full height of the bar.
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: GerfautTouch.target,
            minWidth: GerfautTouch.target,
          ),
          child: Center(
            widthFactor: 1,
            child: StatusPill.tone(
              tone: mark.tone,
              icon: mark.icon,
              label: words.label,
            ),
          ),
        ),
      ),
    );
  }
}
