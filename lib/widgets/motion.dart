import 'package:flutter/material.dart';

import '../core/money.dart';
import '../theme/tokens.dart';

/// Money that counts up to its value, and re-counts when the value changes.
///
/// The number is the whole point of the Plan screen, so it arrives rather
/// than appearing: the eye follows a figure that moves. It is deliberately
/// short — a long count on a figure you read every day becomes a wait.
class CountUpMoney extends StatelessWidget {
  const CountUpMoney({
    super.key,
    required this.amount,
    this.style,
    this.duration = const Duration(milliseconds: 520),
    this.signed = false,
  });

  final Paise amount;
  final TextStyle? style;
  final Duration duration;
  final bool signed;

  @override
  Widget build(BuildContext context) {
    // The real figure is what a screen reader should hear, not whatever
    // frame the tween is on.
    return Semantics(
      label: formatInr(amount, signed: signed),
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: amount.toDouble()),
          duration: context.reduceMotion ? Duration.zero : duration,
          curve: Motion.easeOut,
          builder: (context, value, _) => Text(
            formatInr(value.round(), signed: signed),
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// A section that rises into place once, after [delay].
///
/// Entrances are staggered down a screen so the eye is led through it in
/// reading order. The resting state is visible: if the animation never runs
/// the content is still there, because content that waits on a controller
/// is content that can go missing.
class RiseIn extends StatefulWidget {
  const RiseIn({super.key, required this.child, this.delay = Duration.zero, this.offset = 18});

  final Widget child;
  final Duration delay;
  final double offset;

  /// 70ms apart: close enough to read as one movement, far enough to be a
  /// sequence rather than a flash.
  static Duration step(int index, {int cap = 6}) =>
      Duration(milliseconds: 70 * (index < cap ? index : cap));

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    value: 1, // visible until we know motion is allowed
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || context.reduceMotion) return;
      _c.value = 0;
      await Future<void>.delayed(widget.delay);
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Motion.easeOut);
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) => Opacity(
        opacity: curved.value,
        child: Transform.translate(offset: Offset(0, widget.offset * (1 - curved.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

/// A progress bar whose fill grows to its value.
///
/// The track is a filled neutral from the token set, never a near-invisible
/// tint: a bar at nothing spent has to read as an empty bar, not as nothing.
class AnimatedBar extends StatelessWidget {
  const AnimatedBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
    this.duration = const Duration(milliseconds: 620),
  });

  /// 0..1.
  final double value;
  final Color color;
  final double height;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: context.reduceMotion ? Duration.zero : duration,
        curve: Motion.easeOut,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: height,
          backgroundColor: c.track,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      ),
    );
  }
}

/// One part of a [SpineBar].
@immutable
class SpinePart {
  const SpinePart({required this.value, required this.color, required this.label});
  final num value;
  final Color color;
  final String label;
}

/// The month's money, a bill, or a set of balances, drawn as one divided
/// whole: filled segments with a gap between them.
///
/// The gaps are what make it accessible — each segment only has to contrast
/// with the card behind it, never with the segment beside it, so neighbours
/// can be close in tone without becoming indistinguishable.
///
/// It grows from nothing on first build, and afterwards re-proportions
/// smoothly when the values change, which is what makes it usable on a
/// screen where the numbers move as you type.
class SpineBar extends StatefulWidget {
  const SpineBar({super.key, required this.parts, this.height = 14, this.gap = 3});

  final List<SpinePart> parts;
  final double height;
  final double gap;

  @override
  State<SpineBar> createState() => _SpineBarState();
}

class _SpineBarState extends State<SpineBar> {
  bool _grown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _grown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = [for (final p in widget.parts) if (p.value > 0) p];
    final total = shown.fold<double>(0, (a, p) => a + p.value);
    final motion = context.reduceMotion ? Duration.zero : const Duration(milliseconds: 460);

    return Semantics(
      label: shown.isEmpty ? 'Nothing to divide yet' : [for (final p in shown) p.label].join(', '),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            // An empty whole is still a bar: a track, not a blank line.
            if (shown.isEmpty || total <= 0) {
              return Container(
                height: widget.height,
                decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(widget.height / 2)),
              );
            }
            final gaps = widget.gap * (shown.length - 1);
            final usable = (box.maxWidth - gaps).clamp(0.0, box.maxWidth);
            return SizedBox(
              height: widget.height,
              child: Row(children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) SizedBox(width: widget.gap),
                  AnimatedContainer(
                    duration: motion,
                    curve: Motion.easeOut,
                    width: _grown ? usable * (shown[i].value / total) : 0,
                    decoration: BoxDecoration(
                      color: shown[i].color,
                      borderRadius: BorderRadius.circular(widget.height / 2),
                    ),
                  ),
                ],
              ]),
            );
          },
        ),
      ),
    );
  }
}
