import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';

/// Floating dark pill with a highlight that slides to the active tab, a
/// divider, then the add button.
class PillNavBar extends StatelessWidget {
  const PillNavBar({super.key, required this.labels, required this.index, required this.onSelect, required this.onAdd});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  static const _height = 62.0;
  static const _pad = 6.0;
  static const _addWidth = 52.0;
  static const _dividerWidth = 1.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(_height / 2),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: _height,
          padding: const EdgeInsets.all(_pad),
          decoration: BoxDecoration(
            color: c.navBg,
            borderRadius: BorderRadius.circular(_height / 2),
            border: Border.all(color: Colors.white.withValues(alpha: .07)),
          ),
          // Tabs share whatever is left after the add button, so a fourth
          // tab fits without shortening anyone's label.
          child: LayoutBuilder(builder: (context, box) {
            final tabWidth = (box.maxWidth - _addWidth - _dividerWidth) / labels.length;
            // 66dp per tab is where "Insights" stops fitting at 14sp.
            final fontSize = tabWidth < 72 ? 13.0 : 14.0;
            return Stack(children: [
              AnimatedPositioned(
                duration: context.reduceMotion ? Duration.zero : Motion.slide,
                curve: Motion.drawer,
                left: index * tabWidth,
                top: 0,
                bottom: 0,
                width: tabWidth,
                child: Container(
                  decoration: BoxDecoration(
                    color: c.navPill,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white.withValues(alpha: .08)),
                  ),
                ),
              ),
              Row(children: [
                for (var i = 0; i < labels.length; i++)
                  Semantics(
                    selected: i == index,
                    child: Pressable(
                      onTap: () => onSelect(i),
                      semanticLabel: labels[i],
                      child: SizedBox(
                        width: tabWidth,
                        height: double.infinity,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                                    color: i == index ? c.navTextActive : c.navText,
                                    fontWeight: FontWeight.w500,
                                    fontSize: fontSize,
                                    letterSpacing: -0.15,
                                  ),
                              child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Container(width: _dividerWidth, height: 26, color: Colors.white.withValues(alpha: .14)),
                SizedBox(
                  width: _addWidth,
                  child: Pressable(
                    onTap: onAdd,
                    semanticLabel: 'Add a cash expense',
                    child: Center(
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: const Icon(Icons.add_rounded, color: Color(0xFF0B0B0F), size: 22),
                      ),
                    ),
                  ),
                ),
              ]),
            ]);
          }),
        ),
      ),
    );
  }
}
