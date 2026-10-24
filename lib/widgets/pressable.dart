import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Scales to 0.97 on touch-down so every tap is acknowledged instantly.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap, this.semanticLabel});

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Its own node, so a screen reader announces it as a separate button.
      container: true,
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down && !context.reduceMotion ? 0.97 : 1,
          duration: Motion.press,
          curve: Motion.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Black pill button, the primary action style.
class InkButton extends StatelessWidget {
  const InkButton({super.key, required this.label, required this.onTap, this.trailing, this.height = 50});

  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(Radii.button)),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: c.onInk)),
            if (trailing != null) ...[const SizedBox(width: 8), IconTheme(data: IconThemeData(color: c.onInk, size: 18), child: trailing!)],
          ],
        ),
      ),
    );
  }
}
