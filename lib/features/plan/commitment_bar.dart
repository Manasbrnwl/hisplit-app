import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../theme/tokens.dart';

/// The month's money as one divided whole: spent, promised, free.
///
/// People read a divided whole far faster than three separate numbers, so
/// this is where the screen spends its boldness; everything around it stays
/// quiet. Colour never carries the meaning alone — each segment is named
/// underneath, and `good`/`bad` stay reserved for money in and out.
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
  });

  final Paise spent;
  final Paise promised;
  final Paise free;
  final double spentShare;
  final double promisedShare;
  final double freeShare;

  /// On the brand-coloured Home card the segments need their own palette.
  final bool onDark;

  @override
  State<CommitmentBar> createState() => _CommitmentBarState();
}

class _CommitmentBarState extends State<CommitmentBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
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
    final promisedColor = widget.onDark ? Colors.white.withValues(alpha: .55) : c.brand;
    final freeColor = widget.onDark ? Colors.white.withValues(alpha: .22) : c.surfaceMuted;
    // The track is deliberately quiet, but a legend dot that quiet cannot be
    // seen at all on a dark surface, so the key gets a readable marker.
    final freeDot = widget.onDark ? Colors.white.withValues(alpha: .45) : c.textTertiary;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        label: 'Spent ${formatInr(widget.spent)}, promised ${formatInr(widget.promised)}, '
            'free ${formatInr(widget.free)}',
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _fill,
            builder: (context, _) => LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                const gap = 2.0;
                double seg(double share) => (width * share * _fill.value - gap).clamp(0.0, width);
                return SizedBox(
                  height: 14,
                  child: Stack(children: [
                    // The track, so an empty plan still reads as a bar.
                    Container(
                      width: width,
                      decoration: BoxDecoration(color: freeColor, borderRadius: BorderRadius.circular(7)),
                    ),
                    Row(children: [
                      _Segment(width: seg(widget.spentShare), color: spentColor),
                      if (widget.spentShare > 0 && widget.promisedShare > 0) const SizedBox(width: gap),
                      _Segment(width: seg(widget.promisedShare), color: promisedColor),
                    ]),
                  ]),
                );
              },
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        _Key(color: spentColor, label: 'Spent', amount: widget.spent, onDark: widget.onDark),
        _Key(color: promisedColor, label: 'Promised', amount: widget.promised, onDark: widget.onDark),
        _Key(color: freeDot, label: 'Free', amount: widget.free, onDark: widget.onDark, last: true),
      ]),
    ]);
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.width, required this.color});
  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) => width <= 0
      ? const SizedBox.shrink()
      : Container(
          width: width,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(7)),
        );
}

class _Key extends StatelessWidget {
  const _Key({required this.color, required this.label, required this.amount, required this.onDark, this.last = false});

  final Color color;
  final String label;
  final Paise amount;
  final bool onDark;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final labelColor = onDark ? Colors.white.withValues(alpha: .78) : c.textSecondary;
    final valueColor = onDark ? Colors.white : c.text;
    return Expanded(
      flex: last ? 1 : 1,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
      ]),
    );
  }
}
