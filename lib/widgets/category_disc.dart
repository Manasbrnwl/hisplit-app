import 'package:flutter/material.dart';

import '../core/categories.dart';
import '../theme/tokens.dart';

/// The coloured disc that stands for a category.
///
/// It was copied into five screens, each with its own size and its own idea
/// of what an excluded row looks like. One widget now, so renaming or
/// recolouring a category changes every one of them at once, and so the
/// excluded and initials cases behave the same everywhere.
class CategoryDisc extends StatelessWidget {
  const CategoryDisc({
    super.key,
    required this.category,
    this.size = 40,
    this.excluded = false,
    this.initials,
  });

  final Category category;
  final double size;

  /// A self-transfer or a card bill: not a spend, so it does not wear a
  /// spending colour.
  final bool excluded;

  /// Shown instead of the mark when the row is about a person, because a
  /// name tells the user more than "PP" does.
  final String? initials;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = initials ?? category.mark;
    return Semantics(
      label: excluded ? 'Not counted' : category.name,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
          curve: Motion.easeOut,
          width: size,
          height: size,
          decoration: BoxDecoration(color: excluded ? c.surfaceMuted : category.tint, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: excluded
              ? Icon(Icons.swap_horiz_rounded, size: size * 0.475, color: c.textSecondary)
              : Text(
                  text,
                  style: TextStyle(
                    color: category.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: size * 0.3125,
                    height: 1.1,
                  ),
                ),
        ),
      ),
    );
  }
}
