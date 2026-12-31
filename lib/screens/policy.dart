import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../src/bridge.dart';
import '../src/clipboard.dart';
import '../src/descriptor.dart';
import '../src/models.dart';
import '../src/policy_text.dart';
import '../src/sentence.dart';
import '../src/state.dart';
import '../src/timelocks.dart';
import '../theme/tokens.dart';
import '../widgets/address_chip.dart';
import '../widgets/app_bar.dart';
import '../widgets/buttons.dart';
import '../widgets/facts.dart';
import '../widgets/load_failure.dart';
import '../widgets/motion.dart';
import '../widgets/notice.dart';
import '../widgets/section_card.dart';
import '../widgets/strip.dart';
import '../widgets/status_pill.dart';
import '../widgets/toast.dart';
import '../widgets/wait_bar.dart';
import '../widgets/page_edges.dart';
import '../widgets/readable_width.dart';
import '../widgets/word_glyph.dart';

/// What the descriptor says: who can spend, under which locks, and
/// whether each path is open right now. One page per wallet, a tap
/// from the balance, and the same page for every wallet: a single key
/// gets three lines, a watched address one sentence and its address.
///
/// Nothing here is a balance, so the masked mode has nothing to hide:
/// a policy is structure, and the coin counts are structure too.
class PolicyScreen extends ConsumerWidget {
  const PolicyScreen({super.key, required this.walletId});

  final String walletId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final meta = ref.watch(snapshotProvider(walletId)).value?.meta;
    final name = meta?.name;
    final policy = ref.watch(policyProvider(walletId));

    return Scaffold(
      appBar: GerfautAppBar.text('Policy'),
      body: SafeArea(
        // The page runs on behind the system's bar.
        bottom: false,
        child: ReadableWidth(
          child: ListView(
            padding: pageInsets(context),
            children: [
              // The header carries the wallet's name: the bar says what the
              // page is, the body says whose policy it reads.
              if (name != null) ...[
                // As its owner wrote it: a name set in capitals is no
                // longer the name on the wallet list.
                Text(
                  name,
                  style: tokens.bodySmall.copyWith(color: tokens.textMuted),
                ),
                const SizedBox(height: GerfautSpacing.sm),
              ],
              switch (policy) {
                // A read that failed says so, whatever it carried before;
                // once Try again is under way, the placeholder shows it.
                // The failure and the placeholder fade into one another;
                // the cards stay out of any fade, being most of the page.
                AsyncError(:final error, isLoading: false) => FadeInPlace(
                  state: 'error',
                  child: LoadFailure(
                    what: 'The policy',
                    error: error,
                    centered: false,
                    onRetry: () => ref.invalidate(policyProvider(walletId)),
                  ),
                ),
                // Whatever the page has read stays up: a sync refetches the
                // policy, and a refresh under way still carries the last
                // snapshot, which is no reason to swap the cards for the
                // placeholder. Only a page that never had one waits.
                AsyncValue(value: final snapshot?) => _Loaded(
                  walletId: walletId,
                  snapshot: snapshot,
                  wallet: meta?.kind,
                ),
                _ => const FadeInPlace(
                  state: 'loading',
                  child: PolicyPlaceholder(),
                ),
              },
            ],
          ),
        ),
      ),
    );
  }
}

/// Two quiet blocks where the sentence and the first card will be: no
/// spinner, no shimmer, the shape of what is coming.
class PolicyPlaceholder extends StatelessWidget {
  const PolicyPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    Widget block({required double height, double? width}) => Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: tokens.surfaceSunken,
        borderRadius: BorderRadius.circular(GerfautRadius.md),
      ),
    );
    return Semantics(
      label: 'Loading the policy',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          block(height: 20, width: 240),
          const SizedBox(height: GerfautSpacing.lg),
          block(height: 140),
        ],
      ),
    );
  }
}

/// The descriptor the page shows and copies: the wallet whole, its
/// receive and change branches as one multipath descriptor (`<0;1>`),
/// the form it was most likely imported in. The core reads the policy
/// from the receive branch alone, and that one copied elsewhere would
/// watch the wallet without its change. When the two do not make one
/// descriptor, the receive one, as before.
String shownDescriptor(PolicySnapshot snapshot, WalletKind? wallet) {
  if (wallet is! DescriptorsKind) return snapshot.descriptor;
  final internal = wallet.internal;
  if (internal == null || wallet.external != snapshot.descriptor) {
    return snapshot.descriptor;
  }
  return multipathDescriptor(wallet.external, internal) ?? snapshot.descriptor;
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.walletId, required this.snapshot, this.wallet});

  final String walletId;
  final PolicySnapshot snapshot;

  /// What the vault holds of the wallet: its two branches, when it has.
  final WalletKind? wallet;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final sentence = Text(describePolicy(snapshot), style: tokens.body);

    if (snapshot.kind == PolicyKind.address) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sentence,
          const SizedBox(height: GerfautSpacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: AddressChip(value: snapshot.descriptor, head: 10, tail: 8),
          ),
        ],
      );
    }

    // A single key has one path and it is open: a card would say the
    // sentence a second time. The page keeps to its three lines. The
    // others come in the core's reading order, the primary path first.
    final cards = snapshot.kind == PolicyKind.singleKey
        ? const <Widget>[]
        : [
            for (final branch in snapshot.branches)
              Padding(
                padding: const EdgeInsets.only(bottom: GerfautSpacing.gutter),
                child: _BranchCard(branch: branch, snapshot: snapshot),
              ),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sentence,
        _TimelockNote(walletId: walletId),
        const SizedBox(height: GerfautSpacing.lg),
        ...cards,
        if (snapshot.hasTimeBasedLocks) ...[
          // Said once, under the cards: the last block read opens a lock
          // here, and the median time the network judges by trails it.
          Text(
            'A lock set in time opens once a block passes it. '
            'The network can take an hour or two more to accept a spend.',
            style: tokens.bodySmall.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: GerfautSpacing.lg),
        ] else if (cards.isNotEmpty)
          const SizedBox(height: GerfautSpacing.sm + GerfautSpacing.xs),
        _KeysSection(keys: snapshot.keys),
        const SizedBox(height: GerfautSpacing.lg),
        _DescriptorSection(
          descriptor: shownDescriptor(snapshot, wallet),
          policy: snapshot.policy,
        ),
      ],
    );
  }
}

/// The timelock alert of the wallet, when the core has one: what opens
/// and when, with a way to mute it. Muted, it turns neutral and says
/// what brings it back.
class _TimelockNote extends ConsumerStatefulWidget {
  const _TimelockNote({required this.walletId});

  final String walletId;

  @override
  ConsumerState<_TimelockNote> createState() => _TimelockNoteState();
}

class _TimelockNoteState extends ConsumerState<_TimelockNote> {
  bool _saving = false;

  /// The answer to a tap is said aloud; the note found on the page as it
  /// opens is not.
  bool _answered = false;
  String? _failure;

  Future<void> _mute(bool muted) async {
    if (_saving) return;
    // Held before the await: the alerts are read again even if the page
    // was left meanwhile.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _saving = true;
      _answered = true;
      _failure = null;
    });
    String? failure;
    try {
      await ref.read(bridgeProvider).muteTimelockAlert(widget.walletId, muted);
      if (!mounted) return container.invalidate(timelockAlertsProvider);
      ref.invalidate(timelockAlertsProvider);
      await ref.read(timelockAlertsProvider.future);
    } on BridgeException catch (error) {
      failure = sentence(error.message);
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _failure = failure;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final alert = ref.watch(timelockAlertProvider(widget.walletId));
    final muted = alert?.muted;
    final failure = _failure;
    return OpeningPlace(
      child: alert == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: GerfautSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (muted == null)
                    GerfautNotice(
                      tone: NoticeTone.info,
                      icon: timelockGlyph(alert),
                      liveRegion: _answered,
                      message: '${timelockSentence(alert, counted: true)}.',
                      actionsBelow: true,
                      action: SecondaryButton(
                        label: 'Mute',
                        icon: LucideIcons.bellOff,
                        busy: _saving,
                        onPressed: _saving ? null : () => _mute(true),
                      ),
                    )
                  else
                    // Nothing here asks for attention any more.
                    GerfautNotice(
                      tone: NoticeTone.neutral,
                      icon: LucideIcons.bellOff,
                      liveRegion: _answered,
                      message: mutedSentence(muted),
                      actionsBelow: true,
                      action: SecondaryButton(
                        label: 'Unmute',
                        icon: LucideIcons.bell,
                        busy: _saving,
                        onPressed: _saving ? null : () => _mute(false),
                      ),
                    ),
                  if (failure != null)
                    Padding(
                      padding: const EdgeInsets.only(top: GerfautSpacing.xs),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          failure,
                          style: tokens.bodySmall.copyWith(
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// One way to spend: its role, its condition in words, the keys it
/// names, its locks one a line, and where it stands.
class _BranchCard extends StatelessWidget {
  const _BranchCard({required this.branch, required this.snapshot});

  final PolicyBranch branch;
  final PolicySnapshot snapshot;

  /// The keys the condition names, in order of first mention.
  List<PolicyKey> _keysOf(PolicyCondition condition) {
    final ids = <String>{};
    void walk(PolicyCondition c) {
      switch (c) {
        case KeyCondition(:final keyId):
          ids.add(keyId);
        case ThreshCondition(:final items):
          items.forEach(walk);
        case AfterCondition() || OlderCondition() || PreimageCondition():
          break;
      }
    }

    walk(condition);
    return [for (final id in ids) ?snapshot.keyById(id)];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final keys = _keysOf(branch.condition);
    final status = describeBranchState(branch);
    final waiting = status.waiting;
    final countdown = status.countdown;

    return Container(
      decoration: SectionCard.frame(tokens),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(GerfautSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FieldLabel(branch.label, tokens: tokens),
                const SizedBox(height: GerfautSpacing.sm),
                _ConditionText(
                  line: describeCondition(branch.condition, snapshot),
                  tokens: tokens,
                ),
                if (keys.isNotEmpty) ...[
                  const SizedBox(height: GerfautSpacing.sm + GerfautSpacing.xs),
                  Wrap(
                    spacing: GerfautSpacing.sm,
                    runSpacing: GerfautSpacing.sm,
                    children: [
                      for (final key in keys) _KeyPill(policyKey: key),
                    ],
                  ),
                ],
                if (branch.timelocks.isNotEmpty) ...[
                  const SizedBox(height: GerfautSpacing.sm + GerfautSpacing.xs),
                  for (final lock in branch.timelocks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: GerfautSpacing.xs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FirstLine(
                            style: tokens.bodySmall,
                            child: WordGlyph(
                              LucideIcons.clock,
                              size: 14,
                              color: tokens.textMuted,
                              semanticLabel: 'Timelock',
                            ),
                          ),
                          const SizedBox(width: GerfautSpacing.sm),
                          Expanded(
                            child: Text(
                              describeTimelock(lock),
                              style: tokens.bodySmall.copyWith(
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
          // What the path is worth today, apart from what it asks for.
          Strip(
            place: StripPlace.foot,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StatePill(status: status),
                if (waiting != null) ...[
                  const SizedBox(height: GerfautSpacing.sm),
                  // Counted as locked by the pill, and a block from open.
                  Text(
                    waiting,
                    style: tokens.label.copyWith(color: tokens.textMuted),
                  ),
                ],
                if (countdown != null) ...[
                  const SizedBox(height: GerfautSpacing.sm + GerfautSpacing.xs),
                  _CountdownBlock(
                    countdown: countdown,
                    tone: status.tone,
                    path: branch.label,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The condition as a phrase; a nested threshold puts its parts on
/// their own lines, one level in.
class _ConditionText extends StatelessWidget {
  const _ConditionText({
    required this.line,
    required this.tokens,
    this.depth = 0,
  });

  final ConditionLine line;
  final GerfautTokens tokens;
  final int depth;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          line.text,
          style: depth == 0
              ? tokens.body
              : tokens.bodySmall.copyWith(color: tokens.textMuted),
        ),
        for (final child in line.children)
          Padding(
            padding: const EdgeInsets.only(
              left: GerfautSpacing.md,
              top: GerfautSpacing.xs,
            ),
            child: _ConditionText(
              line: child,
              tokens: tokens,
              depth: depth + 1,
            ),
          ),
      ],
    );
  }
}

/// A key as a neutral chip: its label, then its fingerprint in the
/// data face. No colour: a key is not a state.
class _KeyPill extends StatelessWidget {
  const _KeyPill({required this.policyKey});

  final PolicyKey policyKey;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final fingerprint = policyKey.fingerprint;
    return Semantics(
      label: fingerprint == null
          ? policyKey.label
          : '${policyKey.label}, fingerprint $fingerprint',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: GerfautSpacing.sm,
          vertical: GerfautSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: tokens.surfaceSunken,
          borderRadius: BorderRadius.circular(GerfautRadius.full),
          border: Border.all(color: tokens.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              policyKey.label,
              style: tokens.label.copyWith(color: tokens.text),
            ),
            if (fingerprint != null) ...[
              const SizedBox(width: GerfautSpacing.sm),
              Text(
                fingerprint,
                // Compared character by character with a device: the
                // data size, never smaller.
                style: tokens.data.copyWith(color: tokens.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The state pill of a branch: the confirmed green with a check when
/// open, amber then orange with a clock when it opens soon, neutral
/// otherwise.
class _StatePill extends StatelessWidget {
  const _StatePill({required this.status});

  final BranchStatus status;

  @override
  Widget build(BuildContext context) {
    final (PillTone tone, IconData icon) = switch (status.tone) {
      StateTone.open => (PillTone.confirmed, LucideIcons.check),
      StateTone.soon => (PillTone.pending, LucideIcons.clock),
      StateTone.verySoon => (PillTone.imminent, LucideIcons.clock),
      StateTone.far => (PillTone.neutral, LucideIcons.clock),
      StateTone.idle => (PillTone.neutral, LucideIcons.circleDashed),
      StateTone.secret => (PillTone.neutral, LucideIcons.keyRound),
    };
    return StatusPill.tone(
      tone: tone,
      icon: icon,
      label: status.label,
      semanticLabel: 'State: ${status.label}',
    );
  }
}

/// What stands between the path and its opening: the coin that opens
/// first, in a time and in blocks, how much of its wait is over, and the
/// day that makes. The bar says how near by its colour, the word beside
/// the title says it without.
class _CountdownBlock extends StatelessWidget {
  const _CountdownBlock({
    required this.countdown,
    required this.tone,
    required this.path,
  });

  final Countdown countdown;
  final StateTone tone;

  /// The path as its card names it.
  final String path;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final figure = tokens
        .figureOf(size: 18, weight: FontWeight.w600)
        .copyWith(height: 1.35, letterSpacing: -0.18);
    final quiet = tokens.label.copyWith(color: tokens.textMuted);
    final title = FieldLabel('Next coin to unlock', tokens: tokens);
    Widget opensAround(String date) => Text(
      'Unlocks around $date',
      style: tokens.label.copyWith(color: tokens.text),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: switch (countdown) {
        CountdownOver() => [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FirstLine(
                style: figure,
                child: WordGlyph(
                  LucideIcons.lockOpen,
                  size: 18,
                  color: tokens.confirmed,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(child: Text('Unlocked', style: figure)),
            ],
          ),
          const SizedBox(height: GerfautSpacing.sm),
          const WaitBar.over(),
          const SizedBox(height: 6),
          Text('$path can now spend every coin', style: quiet),
        ],
        UnknownCountdown() => [
          title,
          const SizedBox(height: 2),
          Text(
            'Known after the first sync',
            style: tokens.bodySmall.copyWith(color: tokens.text),
          ),
        ],
        // The pill says how long: only the day is left to say.
        FixedCountdown(:final date) => [
          _Ends(children: [opensAround(date), ?_StepWord.of(tone)]),
        ],
        NextCoinCountdown(
          :final left,
          :final blocks,
          :final date,
          :final progress,
          :final refresh,
        ) =>
          [
            _Ends(children: [title, ?_StepWord.of(tone)]),
            const SizedBox(height: 2),
            _Ends(
              children: [
                Text(left, style: figure),
                if (blocks != null)
                  Text(blocks, style: tokens.figureOf(color: tokens.textMuted)),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: GerfautSpacing.sm),
              WaitBar(progress: progress, tone: tone),
            ],
            SizedBox(height: progress == null ? 2 : 6),
            _Ends(
              children: [
                if (progress != null)
                  // The bar says it to a screen reader.
                  ExcludeSemantics(
                    child: Text(
                      '${waitShare(progress)} of the wait is over',
                      style: quiet,
                    ),
                  ),
                if (date != null) opensAround(date),
              ],
            ),
            if (refresh) ...[
              const SizedBox(height: GerfautSpacing.sm),
              Text(
                'Refresh the timelock: sweep your coins to an address of '
                'this wallet to restart the wait.',
                style: tokens.label.copyWith(color: tokens.text),
              ),
            ],
          ],
      },
    );
  }
}

/// Two short texts at the two ends of a line, one under the other when
/// the line is too short for both.
class _Ends extends StatelessWidget {
  const _Ends({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: GerfautSpacing.sm,
        children: children,
      ),
    );
  }
}

/// "Soon", "Very soon": the step of the wait, with a glyph of its own.
class _StepWord extends StatelessWidget {
  const _StepWord({required this.word, required this.urgent});

  /// Null for a path further off, or open: it has no word.
  static _StepWord? of(StateTone tone) => switch (stepWord(tone)) {
    null => null,
    final word => _StepWord(word: word, urgent: tone == StateTone.verySoon),
  };

  final String word;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final color = urgent ? tokens.imminent : tokens.pending;
    final style = tokens.label.copyWith(
      color: color,
      fontWeight: FontWeight.w600,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FirstLine(
          style: style,
          child: WordGlyph(
            urgent ? LucideIcons.clockAlert : LucideIcons.clock,
            size: 14,
            color: color,
          ),
        ),
        const SizedBox(width: GerfautSpacing.xs),
        Flexible(child: Text(word, style: style)),
      ],
    );
  }
}

/// The keys of the policy: label and fingerprint, then origin path and
/// the key itself, shortened. Selectable, so a fingerprint can be
/// checked against a signing device by copying it out.
class _KeysSection extends StatelessWidget {
  const _KeysSection({required this.keys});

  final List<PolicyKey> keys;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final mono = tokens.data.copyWith(color: tokens.textMuted);
    final name = tokens.bodySmall.copyWith(
      fontWeight: FontWeight.w500,
      fontVariations: const [FontVariation('wght', 500)],
    );
    return Register(
      head: FieldLabel('Keys', tokens: tokens),
      rows: [
        for (final key in keys)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: GerfautSpacing.md,
              vertical: GerfautSpacing.sm + GerfautSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: key.label, style: name),
                      if (key.fingerprint != null)
                        TextSpan(text: '  ·  ${key.fingerprint}', style: mono),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  key.originPath == null
                      ? key.keyShort
                      : '${key.originPath}  ·  ${key.keyShort}',
                  style: tokens.data,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The descriptor as imported, behind a disclosure closed by default,
/// with the normalized policy under it. Both wrap in a box of their
/// own that scrolls past a set height, the way the raw transaction
/// does: a descriptor is one long string, and a line that scrolls
/// sideways hides most of it behind the edge of the phone.
class _DescriptorSection extends StatefulWidget {
  const _DescriptorSection({required this.descriptor, required this.policy});

  final String descriptor;
  final String policy;

  @override
  State<_DescriptorSection> createState() => _DescriptorSectionState();
}

class _DescriptorSectionState extends State<_DescriptorSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            borderRadius: BorderRadius.circular(GerfautRadius.sm),
            onTap: () => setState(() => _open = !_open),
            child: Container(
              // A full touch target around a one-line disclosure.
              constraints: const BoxConstraints(minHeight: GerfautTouch.target),
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WordGlyph(
                    _open ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                    size: 14,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: GerfautSpacing.xs),
                  Flexible(child: FieldLabel('Descriptor', tokens: tokens)),
                ],
              ),
            ),
          ),
        ),
        // The descriptor opens its place rather than pushing the page
        // down in one jump.
        OpeningPlace(child: _open ? _disclosed(tokens) : null),
      ],
    );
  }

  Widget _disclosed(GerfautTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: GerfautSpacing.xs),
        _CodeBox(
          text: widget.descriptor,
          style: tokens.data,
          copyTooltip: 'Copy descriptor',
        ),
        const SizedBox(height: GerfautSpacing.sm),
        Text('Read as', style: tokens.label.copyWith(color: tokens.textMuted)),
        const SizedBox(height: GerfautSpacing.xs),
        _CodeBox(
          text: widget.policy,
          style: tokens.data.copyWith(color: tokens.textMuted),
          copyTooltip: 'Copy policy',
        ),
      ],
    );
  }
}

/// A string to read whole and to copy: a descriptor, a policy. It wraps
/// to the width of the screen inside a sunken box that scrolls past
/// [maxHeight], and the copy button has a column of its own on the
/// right, reserved by the padding, so it never sits on a character.
class _CodeBox extends ConsumerStatefulWidget {
  const _CodeBox({
    required this.text,
    required this.style,
    required this.copyTooltip,
  });

  /// Tall enough for a multisig descriptor, short enough to leave the
  /// keys above it on screen.
  static const double maxHeight = 180;

  final String text;
  final TextStyle style;
  final String copyTooltip;

  @override
  ConsumerState<_CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends ConsumerState<_CodeBox> {
  bool _copied = false;

  Future<void> _copy() async {
    // A descriptor names every address of a wallet, present and future,
    // and the policy read off it says who can spend and when. Neither
    // belongs in the system's clipboard preview or its history.
    final timed = await ref.read(sensitiveClipboardProvider).copy(widget.text);
    if (!mounted) return;
    setState(() => _copied = true);
    Toast.of(context).show(copiedWords('Copied', timed: timed));
    await Future<void>.delayed(GerfautMotion.hold);
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    return Stack(
      children: [
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: _CodeBox.maxHeight),
          decoration: BoxDecoration(
            color: tokens.surfaceSunken,
            borderRadius: BorderRadius.circular(GerfautRadius.md),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              GerfautSpacing.md,
              GerfautSpacing.md,
              GerfautSpacing.xxl,
              GerfautSpacing.md,
            ),
            child: Text(widget.text, style: widget.style),
          ),
        ),
        Positioned(
          top: GerfautSpacing.xs,
          right: GerfautSpacing.xs,
          child: IconButton(
            onPressed: _copy,
            tooltip: widget.copyTooltip,
            iconSize: 16,
            icon: CopyGlyph(copied: _copied, color: tokens.textMuted),
          ),
        ),
      ],
    );
  }
}
