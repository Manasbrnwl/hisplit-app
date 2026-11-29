import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'pressable.dart';

/// A one-line entry on the Home screen: a marker, the fact, and the way in.
///
/// The cards this replaced each took two lines and a 40px disc for one piece
/// of information and one navigational hint. The hint was the chevron's job
/// already, so the second line was spending about twenty vertical pixels on
/// restating it.
///
/// Set [dense] when two of these sit side by side. At half the width there
/// is room for a marker and about eighteen characters, so the chevron and
/// the trailing figure come off: both are chrome, and the whole tile was
/// the tap target anyway.
class CompactRow extends StatelessWidget {
  const CompactRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.semanticLabel,
    this.trailing,
    this.dense = false,
    this.tint,
    this.iconColor,
    this.labelColor,
  });

  final IconData icon;
  final String label;

  /// The figure or the deadline. Kept out of [label] so it cannot be the
  /// part that gets ellipsised when the label is long.
  final String? trailing;
  /// Half-width: no chevron, no trailing figure.
  final bool dense;

  final VoidCallback onTap;
  final String semanticLabel;
  final Color? tint;
  final Color? iconColor;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: Container(
        height: 56,
        padding: EdgeInsets.fromLTRB(12, 0, dense ? 12 : 10, 0),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tint ?? c.surfaceMuted, shape: BoxShape.circle),
            child: Icon(icon, size: 17, color: iconColor ?? c.text),
          ),
          SizedBox(width: dense ? 10 : 11),
          Expanded(
            child: Text(
              label,
              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: labelColor, fontSize: 14.5),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!dense) ...[
            if (trailing case final x?) ...[
              const SizedBox(width: 10),
              Text(x, style: t.bodySmall?.copyWith(color: c.textSecondary), maxLines: 1),
            ],
            Icon(Icons.chevron_right_rounded, size: 18, color: c.textTertiary),
          ],
        ]),
      ),
    );
  }
}
