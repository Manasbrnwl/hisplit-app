import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';
import '../home/home_state.dart';

/// The live popup shown the moment a payment SMS lands. In-app for now; the
/// Android overlay (SYSTEM_ALERT_WINDOW) will render this same widget.
Future<void> showLivePaymentSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x73080810),
    sheetAnimationStyle: AnimationStyle(duration: Motion.enter, curve: Motion.drawer, reverseDuration: const Duration(milliseconds: 240)),
    builder: (_) => const _LivePaymentSheet(),
  );
}

class _LivePaymentSheet extends ConsumerWidget {
  const _LivePaymentSheet();

  static const _sheetBg = Color(0xFF121216);
  static const _glow = Color(0xFFFF7A1A);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(homeProvider);
    final t = Theme.of(context).textTheme;
    final share = (s.pending.amount / s.pending.groupSize).round();
    final overBy = s.otherSpendToday + s.pending.amount - s.dailyBudget;
    final white60 = Colors.white.withValues(alpha: .62);

    return SafeArea(
      minimum: const EdgeInsets.all(8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: Container(
          color: _sheetBg,
          child: Stack(children: [
            // The one dark, glowing moment in an otherwise light app.
            Positioned(
              left: -40,
              right: -40,
              top: -190,
              height: 300,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [_glow.withValues(alpha: .75), _glow.withValues(alpha: .18), _glow.withValues(alpha: 0)], stops: const [0, .55, 1]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
                const SizedBox(height: 18),
                _Chip(text: 'Detected from your HDFC SMS'),
                const SizedBox(height: 18),
                Text('You paid ${s.pending.payee}', style: t.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: .82), fontWeight: FontWeight.w500, fontSize: 16)),
                const SizedBox(height: 2),
                Text(formatInr(s.pending.amount), style: t.displaySmall?.copyWith(color: Colors.white, fontSize: 56)),
                const SizedBox(height: 8),
                if (overBy > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0x2EFF5B2E), borderRadius: BorderRadius.circular(20)),
                    child: Text('${formatInr(overBy)} over today\'s budget', style: const TextStyle(color: Color(0xFFFFA07F), fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .06),
                    border: Border.all(color: Colors.white.withValues(alpha: .08)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(children: [
                    _Row(k: 'Category', v: 'Dining', color: white60, divider: true),
                    _Row(k: 'Split ${s.pending.groupSize} ways', v: 'You pay ${formatInr(share)}', color: white60),
                  ]),
                ),
                const SizedBox(height: 14),
                Pressable(
                  onTap: () {
                    ref.read(homeProvider.notifier).splitPendingEqually();
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Split ${s.pending.groupSize} ways · ${formatInr(share * (s.pending.groupSize - 1))} coming back to you')),
                    );
                  },
                  child: Container(
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [BoxShadow(color: _glow.withValues(alpha: .55), blurRadius: 24, offset: const Offset(0, 8), spreadRadius: -8)],
                    ),
                    child: Text('Split this bill', style: t.labelLarge?.copyWith(color: const Color(0xFF0B0B0F), fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 8),
                Pressable(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      border: Border.all(color: Colors.white.withValues(alpha: .12)),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text('Keep as mine', style: t.labelLarge?.copyWith(color: Colors.white)),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(foregroundColor: Colors.white.withValues(alpha: .7), minimumSize: const Size(88, 48)),
                  child: const Text('Dismiss', style: TextStyle(fontSize: 14)),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.verified_user_outlined, size: 14, color: Colors.white.withValues(alpha: .55)),
                  const SizedBox(width: 6),
                  Text('Read on this phone. Never uploaded.', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .55))),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .1),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.k, required this.v, required this.color, this.divider = false});
  final String k;
  final String v;
  final Color color;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: divider ? BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: .08)))) : null,
      child: Row(children: [
        Expanded(child: Text(k, style: TextStyle(color: color, fontSize: 14))),
        Text(v, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
      ]),
    );
  }
}
