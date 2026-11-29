import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A panel that lets what is behind it show through, blurred.
///
/// Glass only reads as glass when something moves behind it, so it belongs
/// on the surfaces that float over the page — the nav bar and the sheets —
/// and not on the cards, which sit on a flat background and would only lose
/// contrast for an effect with nothing to refract.
///
/// The fill is as open as the text on it allows and no further: a money
/// figure that becomes hard to read the moment a white button scrolls
/// underneath is a worse screen than one without the effect.
class GlassSheet extends StatelessWidget {
  const GlassSheet({super.key, required this.child, this.radius = Radii.sheet});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.glass,
            border: Border(top: BorderSide(color: c.glassEdge)),
            borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
          ),
          child: child,
        ),
      ),
    );
  }
}
