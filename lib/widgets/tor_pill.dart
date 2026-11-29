import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../src/models.dart';
import '../src/state.dart';
import '../theme/tokens.dart';
import 'status_pill.dart';

/// What the Tor pill says: a short label for the bar, and the sentence
/// behind it for a screen reader.
({String label, String spoken}) _torWords(TorActivity activity) {
  return switch (activity) {
    TorOff() => (
      label: 'Tor off',
      spoken: 'Tor off. Your server is reached directly, without Tor.',
    ),
    TorStandby() => (
      label: 'Tor not started',
      spoken: 'Tor not started. Tor starts with the next sync.',
    ),
    TorConnecting(:final percent) => (
      label: percent == null ? 'Tor…' : 'Tor $percent%',
      spoken: percent == null
          ? 'Connecting to Tor.'
          : 'Connecting to Tor, $percent percent.',
    ),
    TorOn(:final via) => (
      label: 'Tor on',
      spoken: via == TorVia.embedded
          ? 'Tor on. Connections go through the built-in Tor.'
          : 'Tor on. Connections go through the Tor app on this phone.',
    ),
    TorFailed(:final error) => (
      label: 'Tor failed',
      spoken: 'Tor failed. ${_sentence(error)}',
    ),
  };
}

/// The core writes its reasons in lower case, without a full stop, to
/// sit inside a longer sentence; after "Tor failed." the reason is a
/// sentence of its own, as on the desktop.
String _sentence(String words) {
  final text = words.trim();
  if (text.isEmpty) return 'No reason was given.';
  final capital = text[0].toUpperCase() + text.substring(1);
  return RegExp(r'[.!?]$').hasMatch(capital) ? capital : '$capital.';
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
