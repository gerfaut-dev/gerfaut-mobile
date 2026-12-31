import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../src/models.dart';
import '../theme/tokens.dart';
import 'fitted_text.dart';
import 'focus_ring.dart';
import 'wallet_icon.dart';
import 'word_glyph.dart';

/// A wallet that holds something, as the bar draws it.
typedef WalletShare = ({String id, String name, WalletIcon icon, int sats});

/// What [sats] are of [total], in whole percents, never rounded into a
/// lie: a wallet that holds something is not 0%, and one that does not
/// hold everything is not 100%.
String percentOf(int sats, int total) {
  if (sats <= 0 || total <= 0) return '0%';
  final percent = 100 * sats / total;
  if (percent < 1) return '<1%';
  if (percent > 99 && sats < total) return '>99%';
  return '${percent.round()}%';
}

/// [percentOf] in words a screen reader does not trip over.
String spokenPercentOf(int sats, int total) => percentOf(
  sats,
  total,
).replaceFirst('<', 'less than ').replaceFirst('>', 'more than ');

/// What each wallet holds of them all: a bar cut in as many parts, in the
/// order of the rows under it, each over its icon, its name where it
/// fits, and its share. The widest part wears the accent.
///
/// A finger on a part chooses its wallet, and [onSelect] hears its id; a
/// second touch, or a touch anywhere outside [region], lets go of it.
/// Sliding goes from a part to the next, and a vertical drag is left to
/// the list the bar scrolls with. The parts too thin for a label are
/// gathered at the end, where each touch goes to the next of them.
///
/// Without [shares] the bar is blank, says nothing, answers nothing, and
/// keeps its room.
class ShareBar extends StatefulWidget {
  const ShareBar({
    super.key,
    required this.shares,
    required this.total,
    required this.selected,
    required this.onSelect,
    required this.format,
  });

  /// In the order of the rows; empty for a blank bar.
  final List<WalletShare> shares;

  /// What they make together, as the core counts it.
  final int total;

  /// The id of the chosen wallet; null for all of them.
  final String? selected;
  final ValueChanged<String?> onSelect;

  /// An amount as the app writes it, for a screen reader.
  final String Function(int sats) format;

  /// The [TapRegion] group of the bar: a control that wears it can be
  /// touched without letting go of the wallet.
  static const Object region = 'share-bar';

  /// How far above the bar a finger still lands on it: the bar and its
  /// labels alone are shorter than a touch target. What is above the bar
  /// stands that much closer.
  static const double reach = 9;

  static const double thickness = 16;

  @override
  State<ShareBar> createState() => _ShareBarState();
}

class _ShareBarState extends State<ShareBar> {
  _Layout? _layout;

  /// What was chosen when the finger came down, and whether that touch
  /// chose something else by itself.
  String? _before;
  bool _fresh = false;

  /// Where a finger came down out of the bar.
  Offset? _outside;

  _Parts? get _parts => _layout?.parts;

  /// The last one said to the parent, which only comes back as
  /// [ShareBar.selected] with the next frame: a fast scroll may take the
  /// touch back before it.
  late String? _said = widget.selected;

  @override
  void didUpdateWidget(ShareBar old) {
    super.didUpdateWidget(old);
    _said = widget.selected;
  }

  void _choose(String? id) {
    if (id == _said) return;
    _said = id;
    widget.onSelect(id);
  }

  /// The part under the finger becomes the chosen one; the end part
  /// starts from the first of its wallets.
  void _reach(int index) => _choose(_parts!.at(index).first.id);

  void _down(double x) {
    final layout = _layout;
    if (layout == null) return;
    _before = widget.selected;
    final index = layout.partAt(x);
    _fresh = layout.parts.indexOf(widget.selected) != index;
    if (_fresh) _reach(index);
  }

  void _slide(double x) {
    final layout = _layout;
    if (layout == null) return;
    final index = layout.partAt(x);
    if (layout.parts.indexOf(widget.selected) != index) _reach(index);
  }

  /// A touch on the part already chosen: on to the next of the end part,
  /// or back to all the wallets.
  void _tap() {
    final parts = _parts;
    if (parts == null || _fresh) return;
    final at = parts.gathered.indexWhere((s) => s.id == widget.selected);
    _choose(
      at >= 0 && at < parts.gathered.length - 1
          ? parts.gathered[at + 1].id
          : null,
    );
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final parts = _parts;
    if (parts == null || event is KeyUpEvent) return KeyEventResult.ignored;
    final steps = [null, for (final share in parts.steps) share.id];
    final at = steps.indexOf(widget.selected);
    final to = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => at + 1,
      LogicalKeyboardKey.arrowLeft => at - 1,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => steps.length - 1,
      LogicalKeyboardKey.escape when at > 0 => 0,
      _ => null,
    };
    if (to == null) return KeyEventResult.ignored;
    _choose(steps[to.clamp(0, steps.length - 1)]);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final type = _Type.of(context, tokens);
    final height = max(
      GerfautTouch.target,
      ShareBar.reach + ShareBar.thickness + _Type.gap + type.line,
    );
    if (widget.shares.isEmpty) {
      _layout = null;
      return Container(
        height: height,
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.only(top: ShareBar.reach),
        child: Container(
          height: ShareBar.thickness,
          decoration: BoxDecoration(
            color: tokens.surfaceSunken,
            border: Border.all(color: tokens.border),
            borderRadius: const BorderRadius.all(_Bar.outer),
          ),
        ),
      );
    }
    return TapRegion(
      groupId: ShareBar.region,
      // A touch elsewhere leaves the wallet, a drag does not: its lit row
      // may stand further down the list.
      onTapOutside: (event) => _outside = event.position,
      onTapUpOutside: (event) {
        final from = _outside;
        _outside = null;
        if (from != null && (event.position - from).distance < kTouchSlop) {
          _choose(null);
        }
      },
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, box) {
            final layout = _layout = _Layout.of(
              widget.shares,
              widget.total,
              box.maxWidth,
              type,
            );
            return _semantics(
              layout.parts,
              FocusRing(
                gap: 0,
                child: Focus(
                  onKeyEvent: _key,
                  child: RawGestureDetector(
                    behavior: HitTestBehavior.opaque,
                    gestures: {
                      _PartRecognizer:
                          GestureRecognizerFactoryWithHandlers<_PartRecognizer>(
                            () => _PartRecognizer(debugOwner: this),
                            (recognizer) => recognizer
                              ..onDown = _down
                              ..onSlide = _slide
                              ..onTap = _tap
                              ..onCancel = () => _choose(_before),
                          ),
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(top: ShareBar.reach),
                      child: _Bar(
                        layout: layout,
                        total: widget.total,
                        selected: widget.selected,
                        type: type,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// One stop for a screen reader, which goes from a wallet to the next
  /// as it goes along a slider.
  Widget _semantics(_Parts parts, Widget child) {
    final steps = [null, ...parts.steps];
    final at = max(0, steps.indexWhere((s) => s?.id == widget.selected));
    String said(WalletShare? share) => share == null
        ? 'All wallets, ${widget.format(widget.total)}'
        : '${share.name}, ${spokenPercentOf(share.sats, widget.total)}, '
              '${widget.format(share.sats)}';
    final next = at < steps.length - 1 ? steps[at + 1] : null;
    return Semantics(
      container: true,
      excludeSemantics: true,
      slider: true,
      label: 'Share of each wallet',
      value: said(steps[at]),
      increasedValue: next == null ? null : said(next),
      decreasedValue: at == 0 ? null : said(steps[at - 1]),
      onIncrease: next == null ? null : () => _choose(next.id),
      onDecrease: at == 0 ? null : () => _choose(steps[at - 1]?.id),
      child: child,
    );
  }
}

/// The type of the labels, at the reader's text size.
class _Type {
  const _Type._({
    required this.style,
    required this.strong,
    required this.scaler,
    required this.glyph,
    required this.chevron,
    required this.line,
  });

  factory _Type.of(BuildContext context, GerfautTokens tokens) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = tokens.label.copyWith(
      letterSpacing: 0,
      color: tokens.textMuted,
    );
    final glyph = WordGlyph.sizeAt(context, 14);
    return _Type._(
      style: style,
      strong: style.copyWith(
        color: tokens.text,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
      ),
      scaler: scaler,
      glyph: glyph,
      chevron: scaler.scale(12),
      line: max(glyph, lineHeight(style, scaler)),
    );
  }

  /// Between the bar and its labels.
  static const double gap = 6;

  /// Between a glyph and its words.
  static const double glyphGap = GerfautSpacing.xs;

  /// Between a label and whatever follows it.
  static const double air = 6;

  /// Before the chevron that says there is another wallet.
  static const double chevronGap = 2;

  final TextStyle style;
  final TextStyle strong;
  final TextScaler scaler;
  final double glyph;
  final double chevron;

  /// How tall a label is.
  final double line;

  /// Measured in the heavier weight, which part of it wears: a hair too
  /// wide rather than cut.
  double words(String text) => textWidth(text, strong, scaler) + 2;

  /// A wallet's label, and the air after it.
  double label(String percent, [String? name]) =>
      glyph +
      _Type.glyphGap +
      textWidth(name == null ? percent : '$name $percent', strong, scaler) +
      air;
}

/// Which wallets the bar shows one by one, and which it gathers.
class _Parts {
  const _Parts(this.single, this.gathered);

  /// One part each.
  final List<WalletShare> single;

  /// Together in one last part; empty, or two at least.
  final List<WalletShare> gathered;

  int get length => single.length + (gathered.isEmpty ? 0 : 1);

  /// The wallets of the part at [index].
  List<WalletShare> at(int index) =>
      index < single.length ? [single[index]] : gathered;

  /// Every wallet, in the order they are gone through.
  List<WalletShare> get steps => [...single, ...gathered];

  /// The part [id] is in; -1 without one.
  int indexOf(String? id) {
    if (id == null) return -1;
    for (var index = 0; index < length; index++) {
      if (at(index).any((share) => share.id == id)) return index;
    }
    return -1;
  }
}

/// Where everything goes, for one width and one text size.
class _Layout {
  const _Layout._({
    required this.parts,
    required this.widths,
    required this.lefts,
    required this.widest,
    required this.widestLabelled,
    required this.named,
    required this.endWords,
    required this.endSpelled,
    required this.endRight,
    required this.endRoom,
  });

  factory _Layout.of(
    List<WalletShare> shares,
    int total,
    double run,
    _Type type,
  ) {
    String percent(WalletShare share) => percentOf(share.sats, total);
    final widest = shares.reduce((a, b) => b.sats > a.sats ? b : a);
    final small = {
      for (final share in shares)
        if (share.id != widest.id &&
            type.label(percent(share)) > share.sats / total * run - gap)
          share.id,
    };

    while (true) {
      final kept = [
        for (final share in shares)
          if (!small.contains(share.id)) share,
      ];
      final others = [
        for (final share in shares)
          if (small.contains(share.id)) share,
      ];
      // Only one is too thin: it needs no gathering, only the end of the
      // bar, where its label can stand to the left of it.
      final parts = others.length == 1
          ? _Parts([...kept, others.single], const [])
          : _Parts(kept, others);
      final widths = _widths(parts, total, run);

      // The last label ends with the bar when it is wider than its part,
      // over the room the one before it leaves.
      final last = parts.length - 1;
      final before = last > 0 ? parts.single[last - 1] : null;
      final free = before == null
          ? 0.0
          : max(
              0.0,
              widths[last - 1] + gap - type.label(percent(before)) - _Type.air,
            );
      final String? words;
      final bool spelled;
      final double wide;
      final gathered = parts.gathered;
      if (gathered.isEmpty) {
        words = null;
        spelled = false;
        wide = type.label(percent(parts.single[last]));
      } else {
        final sum = percentOf(_sum(gathered), total);
        final count = gathered.length;
        final long = '$count others ';
        spelled = type.words('$long$sum') - widths[last] <= free;
        words = spelled ? long : '+$count ';
        wide = type.words('$words$sum');
      }
      // The one before it has no room left for its own label: it joins
      // the small ones.
      if (wide - widths[last] > free &&
          before != null &&
          before.id != widest.id) {
        small.add(before.id);
        continue;
      }

      final spill = max(0.0, wide - widths[last]);
      final lefts = <double>[];
      var left = 0.0;
      for (final width in widths) {
        lefts.add(left);
        left += width + gap;
      }
      bool fits(int index) {
        final share = parts.single[index];
        final room =
            widths[index] -
            (index == last - 1 && spill > 0 ? spill + _Type.air : 0);
        return type.label(percent(share), share.name) <= room;
      }

      final named = [for (var i = 0; i < parts.single.length; i++) fits(i)];
      // Among many wallets of one size, even the widest part may be too
      // thin for its share: it goes without, rather than over the next.
      final top = parts.indexOf(widest.id);
      final labelled =
          top == last ||
          type.label(percent(widest)) <=
              (top == last - 1
                      ? run - max(wide, widths[last])
                      : lefts[top + 1]) -
                  lefts[top];
      return _Layout._(
        parts: parts,
        widths: widths,
        lefts: lefts,
        widest: top,
        widestLabelled: labelled,
        named: named,
        endWords: words,
        endSpelled: spelled,
        endRight: spill > 0,
        endRoom: before == null
            ? run
            : run -
                  lefts[last - 1] -
                  type.label(
                    percent(before),
                    named[last - 1] ? before.name : null,
                  ),
      );
    }
  }

  /// Between two parts.
  static const double gap = 3;

  /// A part narrower than this is no longer seen as one.
  static const double _thinnest = 6;

  final _Parts parts;
  final List<double> widths;
  final List<double> lefts;

  /// The part of the wallet that holds the most.
  final int widest;

  /// Whether it has room for its own label. The others always do: those
  /// that do not are gathered.
  final bool widestLabelled;

  /// Whether each single part has room for its name.
  final List<bool> named;

  /// Before the share of the gathered wallets; null without any.
  final String? endWords;

  /// They had the room to be spelled out: "3 others", not "+3".
  final bool endSpelled;

  /// Whether the last label ends with the bar, wider than its part.
  final bool endRight;

  /// The widest the last label may be, clear of the one before it.
  final double endRoom;

  static int _sum(List<WalletShare> shares) =>
      shares.fold(0, (sum, share) => sum + share.sats);

  static List<double> _widths(_Parts parts, int total, double run) {
    final room = run - gap * (parts.length - 1);
    final widths = [
      for (var i = 0; i < parts.length; i++)
        max(_thinnest, _sum(parts.at(i)) / total * room),
    ];
    // What the thinnest were given is taken from the widest.
    final widest = widths.indexOf(widths.reduce(max));
    widths[widest] -= widths.fold(0.0, (sum, width) => sum + width) - room;
    return widths;
  }

  /// The part a finger at [x] touches. Every part answers over a full
  /// touch target, taken from those that have some to spare.
  int partAt(double x) {
    final last = widths.length - 1;
    final own = [
      for (final (i, width) in widths.indexed)
        width + (i == 0 || i == last ? gap / 2 : gap),
    ];
    final run = own.fold(0.0, (sum, width) => sum + width);
    final least = min(GerfautTouch.target, run / own.length);
    var lack = 0.0;
    var spare = 0.0;
    for (final width in own) {
      lack += max(0, least - width);
      spare += max(0, width - least);
    }
    var end = 0.0;
    for (final (i, width) in own.indexed) {
      end += width < least
          ? least
          : width - (spare == 0 ? 0 : (width - least) * lack / spare);
      if (x < end) return i;
    }
    return last;
  }

  /// The place of the gathered wallet at [index] inside the last part,
  /// wide enough to be seen.
  ({double left, double width}) sliceOf(int index) {
    final whole = widths.last;
    final sum = _sum(parts.gathered);
    final width = max(3.0, parts.gathered[index].sats / sum * whole);
    final before = _sum(parts.gathered.sublist(0, index)) / sum * whole;
    return (left: min(before, whole - width), width: width);
  }
}

/// The parts and their labels.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.layout,
    required this.total,
    required this.selected,
    required this.type,
  });

  final _Layout layout;
  final int total;
  final String? selected;
  final _Type type;

  static const Radius outer = Radius.circular(5);
  static const Radius _inner = Radius.circular(2);

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<GerfautTokens>()!;
    final parts = layout.parts;
    final chosen = parts.indexOf(selected);
    final slice = parts.gathered.indexWhere((s) => s.id == selected);
    // Opaque, so that a part looks the same whatever is behind it.
    final rest = tokens.gaugeEdge;
    final last = parts.length - 1;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i <= last; i++) ...[
          Positioned(
            left: layout.lefts[i],
            width: layout.widths[i],
            height: ShareBar.thickness,
            child: AnimatedContainer(
              duration: GerfautMotion.reduced(context)
                  ? Duration.zero
                  : GerfautMotion.fast,
              curve: GerfautMotion.ease,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                // In the last part, only the slice of the chosen wallet
                // lights up.
                color:
                    (chosen < 0 ? i == layout.widest : i == chosen) &&
                        !(i == last && slice >= 0)
                    ? tokens.primary
                    : rest,
                borderRadius: BorderRadius.horizontal(
                  left: i == 0 ? outer : _inner,
                  right: i == last ? outer : _inner,
                ),
              ),
              child: i == last && slice >= 0
                  ? _slice(layout.sliceOf(slice), tokens.primary)
                  : null,
            ),
          ),
          if (i != layout.widest || layout.widestLabelled)
            if (i < last || parts.gathered.isEmpty)
              _place(i, layout.endRight, _walletLabel(i, chosen))
            else
              _gatheredLabel(i, chosen, slice),
        ],
      ],
    );
  }

  Widget _slice(({double left, double width}) at, Color color) => Stack(
    children: [
      Positioned(
        left: at.left,
        width: at.width,
        top: 0,
        bottom: 0,
        child: ColoredBox(color: color),
      ),
    ],
  );

  /// Under the start of its part, or up to the end of the bar.
  Widget _place(int index, bool right, Widget label) => Positioned(
    left: right && index == layout.parts.length - 1
        ? null
        : layout.lefts[index],
    right: right && index == layout.parts.length - 1 ? 0 : null,
    top: ShareBar.thickness + _Type.gap,
    height: type.line,
    child: label,
  );

  /// The share stands out, unless another wallet is the one chosen.
  TextStyle _shareStyle(int index, int chosen) =>
      chosen < 0 || chosen == index ? type.strong : type.style;

  Widget _walletLabel(int index, int chosen) {
    final share = layout.parts.single[index];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        WalletGlyph(share.icon, size: type.glyph, color: type.style.color),
        const SizedBox(width: _Type.glyphGap),
        _text([
          if (layout.named[index]) TextSpan(text: '${share.name} '),
          TextSpan(
            text: percentOf(share.sats, total),
            style: _shareStyle(index, chosen),
          ),
        ]),
      ],
    );
  }

  /// How many wallets the last part gathers, and what they hold; while
  /// one of them is chosen, which one it is, and that a touch goes on to
  /// the next.
  Widget _gatheredLabel(int index, int chosen, int slice) {
    final gathered = layout.parts.gathered;
    if (slice < 0) {
      return _place(
        index,
        layout.endRight,
        _text([
          TextSpan(text: layout.endWords),
          TextSpan(
            text: percentOf(_Layout._sum(gathered), total),
            style: _shareStyle(index, chosen),
          ),
        ]),
      );
    }
    final rank = '${slice + 1} of ${gathered.length}';
    const next = ' · Next';
    final more = slice < gathered.length - 1;
    // These words may be longer than the count they replace: they give
    // way before the label beside them does.
    final arrow = _Type.chevronGap + type.chevron;
    final room = layout.endRoom;
    final short = type.words(rank) + arrow;
    final long = type.words('$rank$next') + arrow;
    final says = more && layout.endSpelled && long <= room;
    final points = more && (says || short <= room);
    final wide = says ? long : (points ? short : type.words(rank));
    return _place(
      index,
      layout.endRight || wide > layout.widths.last,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _text([
            TextSpan(text: rank, style: type.strong),
            if (says) const TextSpan(text: next),
          ]),
          if (points) ...[
            const SizedBox(width: _Type.chevronGap),
            Icon(
              LucideIcons.chevronRight,
              size: type.chevron,
              color: type.strong.color,
            ),
          ],
        ],
      ),
    );
  }

  Widget _text(List<InlineSpan> spans) => Text.rich(
    TextSpan(children: spans),
    style: type.style,
    maxLines: 1,
    softWrap: false,
  );
}

/// The finger on the bar. It answers as it comes down; past a few pixels
/// sideways the drag is the bar's, and until then a drag up or down is
/// taken by the list, which cancels the touch.
class _PartRecognizer extends OneSequenceGestureRecognizer {
  _PartRecognizer({super.debugOwner});

  ValueChanged<double>? onDown;
  ValueChanged<double>? onSlide;

  /// The finger left without having slid.
  VoidCallback? onTap;
  VoidCallback? onCancel;

  static const double _slop = 8;

  int? _pointer;
  Offset _start = Offset.zero;
  bool _sliding = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    // One finger at a time.
    if (_pointer != null) return;
    super.addAllowedPointer(event);
    _pointer = event.pointer;
    _start = event.position;
    _sliding = false;
    onDown?.call(event.localPosition.dx);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    switch (event) {
      case PointerMoveEvent():
        final moved = event.position - _start;
        if (!_sliding &&
            moved.dx.abs() > _slop &&
            moved.dx.abs() > moved.dy.abs()) {
          _sliding = true;
          resolve(GestureDisposition.accepted);
        }
        if (_sliding) onSlide?.call(event.localPosition.dx);
      case PointerUpEvent():
        final slid = _sliding;
        _pointer = null;
        resolve(GestureDisposition.accepted);
        if (!slid) onTap?.call();
      case PointerCancelEvent():
        _cancel();
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer != _pointer) return;
    _cancel();
    stopTrackingPointer(pointer);
  }

  void _cancel() {
    _pointer = null;
    resolve(GestureDisposition.rejected);
    onCancel?.call();
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  void dispose() {
    // The bar goes with a finger on it: whoever took it away has settled
    // what is chosen.
    _pointer = null;
    super.dispose();
  }

  @override
  String get debugDescription => 'share bar';
}
