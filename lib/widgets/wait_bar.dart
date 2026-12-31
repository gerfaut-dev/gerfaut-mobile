import 'package:flutter/material.dart';

import '../src/policy_text.dart';
import '../theme/tokens.dart';

/// How much of a wait is over, in one bar: full is behind, empty is
/// ahead, and the colour says how near the opening is. While it lasts,
/// both parts keep [_least] to be seen by, so a wait just begun never
/// looks empty nor one about to end complete.
class WaitBar extends StatelessWidget {
  const WaitBar({super.key, required this.progress, required this.tone});

  /// The wait over: the bar full, in green.
  const WaitBar.over({super.key}) : progress = null, tone = StateTone.open;

  /// 0 to 1; null once it is over.
  final double? progress;

  final StateTone tone;

  static const double height = 16;
  static const double _radius = 5;
  static const double _least = 6;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final progress = this.progress;
    return Semantics(
      label: progress == null
          ? 'The wait is over'
          : '${waitShare(progress).replaceFirst('<', 'Less than ')} '
                'of the wait is over',
      child: CustomPaint(
        size: const Size(double.infinity, height),
        painter: _WaitPainter(
          progress: progress,
          full: switch (tone) {
            StateTone.open => tokens.confirmed,
            StateTone.soon => tokens.pendingFill,
            StateTone.verySoon => tokens.imminentFill,
            StateTone.far ||
            StateTone.idle ||
            StateTone.secret => tokens.primary,
          },
          empty: tokens.surfaceSunken,
          edge: tokens.gaugeEdge,
        ),
      ),
    );
  }
}

class _WaitPainter extends CustomPainter {
  const _WaitPainter({
    required this.progress,
    required this.full,
    required this.empty,
    required this.edge,
  });

  final double? progress;
  final Color full;
  final Color empty;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = Radius.circular(WaitBar._radius);
    final shape = RRect.fromRectAndRadius(Offset.zero & size, radius);
    final paint = Paint()..color = empty;
    canvas
      ..clipRRect(shape)
      ..drawRRect(shape, paint)
      // Under the full part, which runs to the edges of the shape.
      ..drawRRect(
        shape.deflate(0.5),
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    final progress = this.progress;
    final width = switch (progress) {
      null => size.width,
      <= 0 => 0.0,
      _ => (size.width * progress).clamp(
        WaitBar._least,
        size.width - WaitBar._least,
      ),
    };
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, size.height),
      paint..color = full,
    );
  }

  @override
  bool shouldRepaint(_WaitPainter old) =>
      old.progress != progress ||
      old.full != full ||
      old.empty != empty ||
      old.edge != edge;
}
