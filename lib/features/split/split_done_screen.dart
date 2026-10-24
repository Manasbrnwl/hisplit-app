import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../people/people_sheets.dart';

/// The peak of the flow: the bill is sorted and the money coming back is
/// counted up. Rare, so it earns a little motion.
class SplitDoneScreen extends ConsumerStatefulWidget {
  const SplitDoneScreen({super.key, required this.title, required this.payer, required this.myShare, required this.shares, required this.fromTxn});
  final String title;
  final PeopleData? payer; // null: the user paid
  final Paise myShare;
  final List<(PeopleData, Paise)> shares;
  final bool fromTxn;

  @override
  ConsumerState<SplitDoneScreen> createState() => _SplitDoneScreenState();
}

class _SplitDoneScreenState extends ConsumerState<SplitDoneScreen> with SingleTickerProviderStateMixin {
  late final _count = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  Paise get _headline => widget.payer == null ? widget.shares.fold(0, (a, s) => a + s.$2) : widget.myShare;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.reduceMotion) {
        _count.value = 1;
      } else {
        _count.forward();
      }
    });
  }

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final today = ref.watch(todaySummaryProvider).value;
    final payerFirst = widget.payer?.name.split(' ').first;
    final tiers = [c.brandSoft, const Color(0xFFC5CEFF), const Color(0xFF97A4FF)];
    final visible = widget.shares.take(3).toList();

    return Scaffold(
      body: Padding(
        padding: EdgeInsets.fromLTRB(Space.cardInset, MediaQuery.paddingOf(context).top + 28, Space.cardInset, MediaQuery.paddingOf(context).bottom + 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${widget.title} · just now', style: t.bodySmall),
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'All sorted.\n'),
                  TextSpan(
                    text: widget.payer == null ? 'Here\'s who owes you.' : 'You owe $payerFirst your share.',
                    style: TextStyle(color: c.textTertiary),
                  ),
                ]),
                style: t.headlineMedium,
              ),
            ]),
          ),
          const SizedBox(height: 22),
          // Stacked cards, one per friend, tucked behind the total.
          for (var i = 0; i < visible.length; i++)
            _Rise(
              delay: Duration(milliseconds: 60 + 80 * i),
              child: Container(
                height: 64,
                // Each card tucks 16px under the one above it.
                transform: Matrix4.translationValues(0, -16.0 * i, 0),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                decoration: BoxDecoration(color: tiers[(i + 3 - visible.length).clamp(0, 2)], borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
                child: Row(children: [
                  Expanded(child: Text(visible[i].$1.name.split(' ').first, style: t.titleMedium?.copyWith(color: const Color(0xFF1522B8)))),
                  Text(formatInr(visible[i].$2), style: t.bodyLarge?.copyWith(color: const Color(0xFF1522B8))),
                ]),
              ),
            ),
          _Rise(
            delay: Duration(milliseconds: 60 + 80 * visible.length),
            child: Container(
              transform: Matrix4.translationValues(0, -16.0 * visible.length, 0),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: c.brand, borderRadius: BorderRadius.circular(24)),
              child: Column(children: [
                Row(children: [
                  Expanded(child: Text(widget.payer == null ? 'Coming back' : 'You owe $payerFirst', style: t.titleMedium?.copyWith(color: Colors.white))),
                  Text('${widget.shares.length + 1}-way split', style: t.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
                ]),
                const SizedBox(height: 22),
                AnimatedBuilder(
                  animation: _count,
                  builder: (_, __) => Text(
                    formatInr((_headline * Curves.easeOutQuart.transform(_count.value)).round()),
                    style: t.displaySmall?.copyWith(color: Colors.white, fontSize: 54),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  widget.payer == null ? 'Settles itself when their UPI payment lands in your SMS' : 'Your share counts towards your spending',
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(color: Colors.white.withValues(alpha: .82)),
                ),
              ]),
            ),
          ),
          if (widget.fromTxn && today != null)
            Transform.translate(
              offset: Offset(0, -16.0 * visible.length + 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(color: today.overBudget ? c.badSoft : c.goodSoft, borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  Icon(today.overBudget ? Icons.trending_down_rounded : Icons.check_rounded, color: today.overBudget ? c.bad : c.good, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      today.overBudget ? 'Today is now ${formatInr(today.spent)}, still ${formatInr(-today.left)} over' : 'Back under today\'s budget · ${formatInr(today.left)} left',
                      style: t.bodyLarge?.copyWith(fontSize: 14, color: today.overBudget ? c.bad : c.good),
                    ),
                  ),
                ]),
              ),
            ),
          const Spacer(),
          SheetButton(label: 'Done', onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)),
        ]),
      ),
    );
  }
}

class _Rise extends StatelessWidget {
  const _Rise({required this.delay, required this.child});
  final Duration delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600) + delay,
      curve: Interval(delay.inMilliseconds / (600 + delay.inMilliseconds), 1, curve: Motion.easeOut),
      builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, -22 * (1 - v)), child: child)),
      child: child,
    );
  }
}
