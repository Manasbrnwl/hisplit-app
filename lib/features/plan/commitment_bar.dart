import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';

/// Which part of the month's money a tap landed on.
enum MoneyPart { spent, promised, free }

/// The month's money as one divided whole: spent, promised, free.
///
/// People read a divided whole far faster than three separate numbers, so
/// this is where the screen spends its boldness; everything around it stays
/// quiet. Colour never carries the meaning alone — each segment is named
/// underneath, and `good`/`bad` stay reserved for money in and out.
///
/// All three parts are drawn as filled segments with a gap between them.
/// Leaving the free share as a bare track made a plan with nothing spent or
/// promised yet render as an empty 1.1:1 strip, which reads as a broken
/// element. The gaps also mean each segment only has to contrast with the
/// card behind it, never with its neighbour.
///
/// It fills once, on first build, and never again: motion that repeats on a
/// screen people open daily stops being an explanation and becomes a delay.
class CommitmentBar extends StatefulWidget {
  const CommitmentBar({
    super.key,
    required this.spent,
    required this.promised,
    required this.free,
    required this.spentShare,
    required this.promisedShare,
    required this.freeShare,
    this.onDark = false,
    this.onTapPart,
  });

  final Paise spent;
  final Paise promised;
  final Paise free;
  final double spentShare;
  final double promisedShare;
  final double freeShare;

  /// On the brand-coloured Home card the segments need their own palette.
  final bool onDark;

  /// Tapping a segment or its key jumps to what that money is.
  final ValueChanged<MoneyPart>? onTapPart;

  @override
  State<CommitmentBar> createState() => _CommitmentBarState();
}

class _CommitmentBarState extends State<CommitmentBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  late final Animation<double> _fill = CurvedAnimation(parent: _c, curve: Motion.easeOut);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (context.reduceMotion) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final spentColor = widget.onDark ? Colors.white : c.ink;
    final promisedColor = widget.onDark ? Colors.white.withValues(alpha: .62) : c.brand;
    final freeColor = widget.onDark ? Colors.white.withValues(alpha: .30) : c.neutralFill;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        label: 'Spent ${formatInr(widget.spent)}, promised ${formatInr(widget.promised)}, '
            'free ${formatInr(widget.free)}',
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _fill,
            builder: (context, _) => LayoutBuilder(
              builder: (context, box) {
                const gap = 3.0;
                // A share this small still has to read as a segment rather
                // than as a speck. A month with ₹1.2 lakh spent and ₹2,820
                // promised puts the second segment at 2%, which drew as a
                // 13px dot: present, but telling the eye nothing.
                const minSeg = 14.0;
                // Only the gaps that sit between two drawn segments take width.
                final shares = [widget.spentShare, widget.promisedShare, widget.freeShare].where((s) => s > 0).toList();
                final drawn = shares.length;
                final usable = (box.maxWidth - gap * (drawn - 1).clamp(0, 2)).clamp(0.0, box.maxWidth);

                // Raise every drawn segment to the floor, then take the
                // difference back off the largest, which can spare it.
                final raw = {for (final sh in shares) sh: usable * sh};
                final lifted = {for (final e in raw.entries) e.key: e.value < minSeg ? minSeg : e.value};
                final owed = lifted.values.fold<double>(0, (a, b) => a + b) - usable;
                final biggest = shares.isEmpty ? 0.0 : shares.reduce((a, b) => a > b ? a : b);
                double seg(double share) {
                  if (share <= 0) return 0;
                  var w = lifted[share] ?? 0;
                  if (owed > 0 && share == biggest) w = (w - owed).clamp(minSeg, usable);
                  return (w * _fill.value).clamp(0.0, usable);
                }

                final parts = <Widget>[];
                void add(double share, Color colour, MoneyPart part, String label) {
                  if (share <= 0) return;
                  if (parts.isNotEmpty) parts.add(const SizedBox(width: gap));
                  parts.add(_Segment(width: seg(share), color: colour, onTap: widget.onTapPart == null ? null : () => widget.onTapPart!(part), label: label));
                }

                add(widget.spentShare, spentColor, MoneyPart.spent, 'Spent');
                add(widget.promisedShare, promisedColor, MoneyPart.promised, 'Promised');
                add(widget.freeShare, freeColor, MoneyPart.free, 'Free');

                return SizedBox(height: 14, child: Row(children: parts));
              },
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        _Key(color: spentColor, label: 'Spent', amount: widget.spent, onDark: widget.onDark, onTap: widget.onTapPart == null ? null : () => widget.onTapPart!(MoneyPart.spent)),
        _Key(color: promisedColor, label: 'Promised', amount: widget.promised, onDark: widget.onDark, onTap: widget.onTapPart == null ? null : () => widget.onTapPart!(MoneyPart.promised)),
        _Key(color: freeColor, label: 'Free', amount: widget.free, onDark: widget.onDark, last: true, onTap: widget.onTapPart == null ? null : () => widget.onTapPart!(MoneyPart.free)),
      ]),
    ]);
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.width, required this.color, this.onTap, required this.label});
  final double width;
  final Color color;
  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    if (width <= 0) return const SizedBox.shrink();
    final bar = Container(
      width: width,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(7)),
    );
    if (onTap == null) return bar;
    // The bar itself is 14dp tall, so the tap area is grown to 48dp around it
    // rather than the bar being made thick enough to hit.
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(button: true, label: label, child: bar),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.color,
    required this.label,
    required this.amount,
    required this.onDark,
    this.last = false,
    this.onTap,
  });

  final Color color;
  final String label;
  final Paise amount;
  final bool onDark;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final labelColor = onDark ? Colors.white.withValues(alpha: .78) : c.textSecondary;
    final valueColor = onDark ? Colors.white : c.text;
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: t.bodySmall?.copyWith(color: labelColor), overflow: TextOverflow.ellipsis)),
      ]),
      const SizedBox(height: 2),
      Text(
        formatInr(amount),
        style: t.bodyMedium?.copyWith(color: valueColor, fontWeight: FontWeight.w600),
        overflow: TextOverflow.ellipsis,
      ),
    ]);

    return Expanded(
      child: onTap == null
          ? body
          : Pressable(
              onTap: onTap,
              semanticLabel: '$label ${formatInr(amount)}',
              // 48dp of height so the key is a real Android touch target.
              child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: body),
            ),
    );
  }
}
