import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'brand.dart';

/// What and why under the falcon — never a blank area.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: GerfautSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A faint watermark, the only decoration the system allows.
            GerfautMark(color: tokens.text.withValues(alpha: 0.08), height: 48),
            const SizedBox(height: GerfautSpacing.lg),
            Text(title, style: tokens.body, textAlign: TextAlign.center),
            const SizedBox(height: GerfautSpacing.sm),
            Text(
              hint,
              style: tokens.bodySmall.copyWith(color: tokens.textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
