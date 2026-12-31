import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../src/ledger.dart';
import '../theme/tokens.dart';

/// The days of a month as the graduations of a ruler, a notch a day. A
/// day that received rises over the line, a day that spent drops under
/// it, a day that did both does both: where in the month to look, before
/// a single row is read. The rows under it say the same in words, so a
/// screen reader passes over it.
class DayScale extends StatelessWidget {
  const DayScale({super.key, required this.days, required this.marks});

  final int days;
  final List<DayMark> marks;

  /// From one day to the next.
  static const double _step = 5;

  /// Every month has the room of the longest one, so the same day falls
  /// at the same place from one month to the next.
  static const Size size = Size(30 * _step + 2, 16);

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    return CustomPaint(
      size: size,
      painter: _DaysPainter(
        days: days,
        marks: marks,
        notch: tokens.textMuted,
        received: tokens.confirmed,
        sent: tokens.text,
      ),
    );
  }
}

class _DaysPainter extends CustomPainter {
  const _DaysPainter({
    required this.days,
    required this.marks,
    required this.notch,
    required this.received,
    required this.sent,
  });

  final int days;
  final List<DayMark> marks;
  final Color notch;
  final Color received;
  final Color sent;

  @override
  void paint(Canvas canvas, Size size) {
    final line = size.height / 2;
    final paint = Paint();
    for (var day = 1; day <= days; day++) {
      // The eye counts from a few longer notches.
      final landmark = day == 1 || day % 10 == 0;
      final reach = landmark ? 4.0 : 2.0;
      paint.color = notch.withValues(alpha: landmark ? 0.6 : 0.4);
      canvas.drawRect(
        Rect.fromLTWH(
          (day - 1) * DayScale._step + 0.5,
          line - reach,
          1,
          2 * reach,
        ),
        paint,
      );
    }
    for (final mark in marks) {
      final x = (mark.day - 1) * DayScale._step;
      if (mark.received) {
        paint.color = received;
        canvas.drawRect(Rect.fromLTWH(x, 0, 2, line), paint);
      }
      if (mark.sent) {
        paint.color = sent;
        canvas.drawRect(Rect.fromLTWH(x, line, 2, line), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DaysPainter old) =>
      old.days != days ||
      old.notch != notch ||
      old.received != received ||
      old.sent != sent ||
      !listEquals(old.marks, marks);
}

/// The history on a ruler, end to end, its notches the days, the months
/// or the years of the calendar: what is chosen in full colour, what is
/// left out faded, and a needle at each bound that is set. The count
/// beside it says the same, so a screen reader passes over it.
class RangeScale extends StatelessWidget {
  const RangeScale({super.key, required this.spread, this.from, this.to});

  final HistorySpread spread;

  /// The bounds, in seconds; null when the range is open on that side.
  final int? from;
  final int? to;

  /// The needles stand a little clear of the marks.
  static const double height = 22;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    return CustomPaint(
      size: const Size(double.infinity, height),
      painter: _RangePainter(
        spread: spread,
        calendar: calendarOf(spread.start, spread.end),
        from: from == null ? null : spread.shareOf(from!),
        to: to == null ? null : spread.shareOf(to!),
        notch: tokens.textMuted,
        received: tokens.confirmed,
        sent: tokens.text,
        bound: tokens.primary,
      ),
    );
  }
}

class _RangePainter extends CustomPainter {
  const _RangePainter({
    required this.spread,
    required this.calendar,
    required this.from,
    required this.to,
    required this.notch,
    required this.received,
    required this.sent,
    required this.bound,
  });

  final HistorySpread spread;
  final List<CalendarNotch> calendar;

  /// The bounds as shares of the way; null when open.
  final double? from;
  final double? to;
  final Color notch;
  final Color received;
  final Color sent;
  final Color bound;

  static const double _left = 0.25;

  @override
  void paint(Canvas canvas, Size size) {
    final line = size.height / 2;
    final paint = Paint();
    for (final CalendarNotch(:at, :name) in calendar) {
      final reach = name != null ? 4.0 : 2.0;
      final inside = at >= (from ?? 0) && at <= (to ?? 1);
      paint.color = notch.withValues(alpha: inside ? 0.6 : _left);
      canvas.drawRect(
        Rect.fromLTWH(at * (size.width - 1), line - reach, 1, 2 * reach),
        paint,
      );
    }
    void mark(double at, bool? kept, Color color, double top) {
      if (kept == null) return;
      paint.color = kept ? color : color.withValues(alpha: _left);
      canvas.drawRect(Rect.fromLTWH(at * (size.width - 2), top, 2, 8), paint);
    }

    for (final moved in spread.marks) {
      mark(moved.at, moved.received, received, line - 8);
      mark(moved.at, moved.sent, sent, line);
    }
    paint.color = bound;
    for (final at in [?from, ?to]) {
      canvas.drawRect(
        Rect.fromLTWH(at * (size.width - 1), 0, 1, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RangePainter old) =>
      old.spread != spread ||
      old.from != from ||
      old.to != to ||
      old.notch != notch ||
      old.received != received ||
      old.sent != sent ||
      old.bound != bound;
}
