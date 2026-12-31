import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../src/disguise.dart';
import '../src/lock.dart';
import '../src/updates.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'dialog.dart';
import 'notice.dart';
import 'word_glyph.dart';

/// Says once that a newer Gerfaut is out, and what is new in it.
///
/// It lives on the home screen and draws nothing there. The window opens
/// as the wallets come on screen, when a newer version is known by then
/// and nothing stands over them: not a page, a menu, a sheet nor another
/// window. Written that way round, a screen added later is kept clear of
/// it from the start. A version found meanwhile waits for the next time,
/// so nothing comes up under a finger.
///
/// The lock takes the home screen away and the window with it,
/// unanswered: it opens again after the unlock. Never while the app is
/// disguised, since its title names Gerfaut.
class UpdateWindow extends ConsumerStatefulWidget {
  const UpdateWindow({super.key});

  @override
  ConsumerState<UpdateWindow> createState() => _UpdateWindowState();
}

class _UpdateWindowState extends ConsumerState<UpdateWindow> {
  /// The home screen is in front, with nothing over it.
  bool _inFront = false;
  bool _open = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inFront = ModalRoute.isCurrentOf(context) ?? false;
    if (inFront && !_inFront) _later(ref.read(updateProvider.notifier).visit);
    _inFront = inFront;
  }

  /// Once the frame is drawn: neither a provider nor a route changes
  /// while one is being built.
  void _later(VoidCallback then) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) then();
      });

  Future<void> _show() async {
    final offer = ref.read(updateProvider).offer;
    final disguise = ref.read(disguiseProvider);
    if (offer == null || _open || !_inFront) return;
    if (!disguise.loaded || disguise.disguised) return;
    if (ref.read(lockProvider).locked) return;
    final updates = ref.read(updateProvider.notifier);
    _open = true;
    updates.shown();
    final closed = await showGerfautDialog<bool>(
      context: context,
      builder: (_) => _Offered(offer: offer),
    );
    _open = false;
    if (closed ?? false) updates.dismiss(offer);
  }

  @override
  Widget build(BuildContext context) {
    final offered = ref.watch(updateProvider.select((s) => s.offer != null));
    if (offered && _inFront && !_open) _later(() => unawaited(_show()));
    return const SizedBox.shrink();
  }
}

/// The window itself. It gives back true when the person closed it,
/// whichever way, and nothing when the app took it down: for the lock, or
/// to open the wallet of a notification. It was not answered then, and
/// comes back at the next visit.
class _Offered extends ConsumerStatefulWidget {
  const _Offered({required this.offer});

  final Offer offer;

  @override
  ConsumerState<_Offered> createState() => _OfferedState();
}

class _OfferedState extends ConsumerState<_Offered> {
  /// The address nothing opened, for the person to type or copy.
  Uri? _refused;

  void _close() => Navigator.of(context).pop(true);

  /// Has the browser open [address]; false when nothing did, and the
  /// window then says it.
  Future<bool> _browse(Uri address) async {
    var opened = false;
    try {
      opened = await launchUrl(address, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Nothing on the phone opens a web address: said below.
    }
    if (mounted) setState(() => _refused = opened ? null : address);
    return opened;
  }

  Future<void> _download() async {
    final address = downloadAddress(
      isCandidate: widget.offer.isCandidate,
      abi: ref.read(abiProvider),
    );
    if (await _browse(address) && mounted) _close();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final offer = widget.offer;
    final muted = tokens.bodySmall.copyWith(color: tokens.textMuted);
    // At a large text size, or on a narrow phone, the room goes to the
    // words: thinner margins, and a button to a line.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final tight = large || MediaQuery.sizeOf(context).width < 360;
    final inside = large ? GerfautSpacing.md : GerfautSpacing.lg;
    final later = SecondaryButton(
      label: 'Later',
      expand: large,
      onPressed: _close,
    );
    final download = PrimaryButton(
      label: 'Download',
      icon: LucideIcons.download,
      expand: large,
      onPressed: () => unawaited(_download()),
    );
    final refused = _refused;
    return PopScope(
      canPop: false,
      // The back gesture and a touch beside the window ask first, which is
      // what tells them from the app taking it down.
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: AlertDialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GerfautRadius.lg),
        ),
        insetPadding: EdgeInsets.symmetric(
          horizontal: tight ? GerfautSpacing.md : 40,
          vertical: GerfautSpacing.lg,
        ),
        titlePadding: EdgeInsets.fromLTRB(
          inside,
          GerfautSpacing.lg,
          inside,
          GerfautSpacing.sm,
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: inside),
        actionsPadding: EdgeInsets.all(inside),
        title: Text('Gerfaut ${offer.version} is available', style: tokens.h2),
        // The words scroll, the buttons stay.
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (offer.isCandidate) ...[
                  _CandidateLine(tokens: tokens),
                  const SizedBox(height: GerfautSpacing.sm),
                ],
                if (offer.notes.isEmpty)
                  Text('You are running $appVersion.', style: muted)
                else ...[
                  Text('New in this version', style: muted),
                  const SizedBox(height: GerfautSpacing.xs),
                  for (final line in offer.notes)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: GerfautSpacing.xs,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ExcludeSemantics(child: Text('•  ', style: muted)),
                          // Plain text, whatever it says.
                          Expanded(child: Text(line, style: tokens.bodySmall)),
                        ],
                      ),
                    ),
                ],
                // Download hands over the file without its page, which says
                // how to check it. Reading that is no answer: the window
                // stays.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Semantics(
                    link: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(GerfautRadius.sm),
                      onTap: () => unawaited(_browse(verifyPage)),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: GerfautTouch.target,
                        ),
                        child: Align(
                          widthFactor: 1,
                          heightFactor: 1,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            'Verify your download',
                            style: muted.copyWith(
                              decoration: TextDecoration.underline,
                              decorationColor: tokens.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (refused != null) ...[
                  const SizedBox(height: GerfautSpacing.sm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'No browser opened. This is the address:',
                      style: tokens.bodySmall,
                    ),
                  ),
                  SelectableText('$refused', style: tokens.bodySmall),
                ],
              ],
            ),
          ),
        ),
        actions: large
            ? [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    later,
                    const SizedBox(height: GerfautSpacing.sm),
                    download,
                  ],
                ),
              ]
            : [later, download],
      ),
    );
  }
}

/// What a release candidate is, on a ground of its own.
class _CandidateLine extends StatelessWidget {
  const _CandidateLine({required this.tokens});

  final GerfautTokens tokens;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: GerfautSpacing.sm + GerfautSpacing.xs,
      vertical: GerfautSpacing.sm,
    ),
    decoration: BoxDecoration(
      color: tokens.surfaceSunken,
      borderRadius: BorderRadius.circular(GerfautRadius.md),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: FirstLine(
            style: tokens.bodySmall,
            child: WordGlyph(
              LucideIcons.flaskConical,
              size: 16,
              color: tokens.text,
            ),
          ),
        ),
        const SizedBox(width: GerfautSpacing.sm),
        Expanded(child: Text(candidateLine, style: tokens.bodySmall)),
      ],
    ),
  );
}
