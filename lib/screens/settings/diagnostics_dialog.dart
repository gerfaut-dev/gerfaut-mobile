import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../src/diagnostics.dart';
import '../../src/lock.dart';
import '../../src/models.dart';
import '../../src/state.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/dialog.dart';
import '../../widgets/load_failure.dart';
import '../../widgets/toast.dart';

/// Opens the diagnostics: the exact text the core writes, to read
/// before it is copied. Nothing leaves the phone but by the user's own
/// paste.
Future<void> showDiagnostics(BuildContext context) {
  return showGerfautDialog<void>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) => const DiagnosticsDialog(),
  );
}

/// Where the diagnostics stand in the dialog.
sealed class _Reading {
  const _Reading();
}

class _Loading extends _Reading {
  const _Loading();
}

class _Read extends _Reading {
  const _Read(this.diagnostic);

  final Diagnostic diagnostic;
}

/// The reading failed. Why is not kept: the core's words are no part
/// of the diagnostics, and the desktop app does not show them either.
class _Failed extends _Reading {
  const _Failed();
}

class DiagnosticsDialog extends ConsumerStatefulWidget {
  const DiagnosticsDialog({super.key});

  @override
  ConsumerState<DiagnosticsDialog> createState() => _DiagnosticsDialogState();
}

class _DiagnosticsDialogState extends ConsumerState<DiagnosticsDialog> {
  _Reading _reading = const _Loading();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Asked only while unlocked: the diagnostics never say more than
    // the lock screen does. Locking closes this dialog anyway.
    if (ref.read(lockProvider).locked) return;
    setState(() => _reading = const _Loading());
    final bridge = ref.read(bridgeProvider);
    try {
      final diagnostic = await bridge.diagnostic(diagnosticContext());
      if (!mounted || ref.read(lockProvider).locked) return;
      setState(() => _reading = _Read(diagnostic));
    } catch (_) {
      if (!mounted) return;
      setState(() => _reading = const _Failed());
    }
  }

  /// The clipboard refused the last copy: the text can still be
  /// selected and copied by hand.
  bool _copyFailed = false;

  Future<void> _copy(String text) async {
    // An ordinary copy, as an address: nothing in the text identifies a
    // wallet.
    final toast = Toast.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      if (mounted) setState(() => _copyFailed = true);
      return;
    }
    if (!mounted) return;
    setState(() => _copyFailed = false);
    toast.show('Copied');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final reading = _reading;
    final text = reading is _Read ? reading.diagnostic.text : null;
    return AlertDialog(
      // A large text size makes the text longer than the screen: the
      // dialog scrolls rather than overflows.
      scrollable: true,
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GerfautRadius.lg),
      ),
      title: Text('Diagnostics', style: tokens.h2),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nothing is sent. Paste it into your report.',
            style: tokens.bodySmall.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: GerfautSpacing.md),
          switch (reading) {
            _Loading() => Semantics(
              liveRegion: true,
              child: Text(
                'Loading…',
                style: tokens.bodySmall.copyWith(color: tokens.textMuted),
              ),
            ),
            _Failed() => LoadFailure(
              what: 'The diagnostics',
              error: null,
              onRetry: _load,
              centered: false,
            ),
            _Read(:final diagnostic) => Container(
              width: double.infinity,
              padding: const EdgeInsets.all(GerfautSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.surfaceSunken,
                borderRadius: BorderRadius.circular(GerfautRadius.md),
                border: Border.all(color: tokens.border),
              ),
              child: SelectableText(
                diagnostic.text,
                style: tokens.data.copyWith(color: tokens.text),
              ),
            ),
          },
          if (_copyFailed) ...[
            const SizedBox(height: GerfautSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                'Not copied: select the text and copy it yourself.',
                style: tokens.bodySmall.copyWith(color: tokens.textMuted),
              ),
            ),
          ],
        ],
      ),
      actions: [
        SecondaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        PrimaryButton(
          label: 'Copy',
          icon: LucideIcons.copy,
          onPressed: text == null ? null : () => _copy(text),
        ),
      ],
    );
  }
}
