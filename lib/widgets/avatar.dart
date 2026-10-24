import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Initials on a gradient that is stable per person, so friends are
/// recognisable in lists before their name is read.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.name, this.seed, this.size = 44, this.you = false});

  final String name;
  final int? seed; // person id; null for "You"
  final double size;
  final bool you;

  static const _gradients = [
    [Color(0xFF7FB8FF), Color(0xFF2130E8)],
    [Color(0xFF7BE3A6), Color(0xFF1A8A50)],
    [Color(0xFFC9A7FF), Color(0xFF7B5CF0)],
    [Color(0xFFFFC48A), Color(0xFFE2531F)],
    [Color(0xFFFF9EC0), Color(0xFFC2185B)],
    [Color(0xFF8FE3E0), Color(0xFF0F7C78)],
  ];

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final g = you ? const [Color(0xFFFFB37A), Color(0xFFE8466B)] : _gradients[(seed ?? 0) % _gradients.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      alignment: Alignment.center,
      child: Text(
        you ? 'You' : initials(name),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: size * (you ? .28 : .32)),
      ),
    );
  }
}

/// A round, ink-or-surface icon button used in screen headers.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.label, required this.onTap, this.ink = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool ink;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      // Its own node, so a screen reader announces it as a separate button.
      container: true,
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: ink ? c.ink : c.surface, shape: BoxShape.circle),
              child: Icon(icon, color: ink ? c.onInk : c.text, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}
