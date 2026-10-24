import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';
import '../ledger/add_cash_sheet.dart';
import '../payment_popup/live_payment_sheet.dart';
import 'home_state.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onOpenPeople, required this.onOpenLedger});

  final VoidCallback onOpenPeople;
  final VoidCallback onOpenLedger;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(homeProvider);
    final c = context.colors;
    final t = Theme.of(context).textTheme;

    final headline2 = s.overBudget ? '${formatInr(-s.leftToday)} over today.' : '${formatInr(s.leftToday)} left for today.';

    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 14, bottom: 120),
      children: [
        _Header(name: '${s.userName} Sharma'),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.screenPad, 22, Space.screenPad, 18),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: 'Hello ${s.userName},\n'),
              TextSpan(text: headline2, style: TextStyle(color: c.textTertiary)),
            ]),
            style: t.headlineMedium,
          ),
        ),
        _BudgetCard(state: s),
        AnimatedSize(
          duration: Motion.enter,
          curve: Motion.easeOut,
          child: s.isSplit
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
                  child: _NeedsSplitCard(pending: s.pending, onTap: () => showLivePaymentSheet(context, ref)),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
          child: Row(children: [
            Expanded(child: _BalanceTile(label: 'Owed to you', amount: s.owedToYou, incoming: true, onTap: onOpenPeople)),
            const SizedBox(width: Space.sm),
            Expanded(child: _BalanceTile(label: 'You owe', amount: s.youOwe, incoming: false, onTap: onOpenPeople)),
          ]),
        ),
        const SizedBox(height: Space.sm),
        _ActivitySheet(items: s.activity, onViewAll: onOpenLedger),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: [Color(0xFFFFB37A), Color(0xFFE8466B)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          alignment: Alignment.center,
          child: const Text('RS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(name, style: Theme.of(context).textTheme.bodyLarge)),
        Pressable(
          semanticLabel: 'Notifications, 1 new',
          onTap: () {},
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(alignment: Alignment.center, children: [
              Container(width: 44, height: 44, decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle)),
              Icon(Icons.notifications_none_rounded, size: 21, color: c.text),
              Positioned(
                top: 12,
                right: 13,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: const Color(0xFFFF5B2E), shape: BoxShape.circle, border: Border.all(color: c.surface, width: 2)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.state});
  final HomeState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = state;
    final barColor = s.overBudget ? c.bad : c.ink;
    final duration = context.reduceMotion ? Duration.zero : const Duration(milliseconds: 700);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 30, offset: Offset(0, 10), spreadRadius: -18)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Spent today', style: t.bodySmall),
        const SizedBox(height: 4),
        AnimatedDefaultTextStyle(
          duration: duration,
          curve: Motion.easeOut,
          style: t.displaySmall!.copyWith(color: s.overBudget ? c.bad : c.text),
          child: Text(formatInr(s.spentToday)),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Text('Daily budget', style: t.bodyLarge)),
          Text(formatInr(s.dailyBudget), style: t.bodyLarge),
        ]),
        const SizedBox(height: 10),
        // Thin limit line: a hairline track with a slightly heavier fill.
        SizedBox(
          height: 5,
          child: LayoutBuilder(builder: (context, box) {
            return Stack(alignment: Alignment.centerLeft, children: [
              Container(height: 3, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(3))),
              AnimatedContainer(
                duration: duration,
                curve: Motion.easeOut,
                width: box.maxWidth * s.budgetUsed,
                height: 5,
                decoration: BoxDecoration(color: barColor, borderRadius: BorderRadius.circular(5)),
              ),
            ]);
          }),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Text(
              s.overBudget ? 'Over by ${formatInr(-s.leftToday)}' : '${(s.budgetUsed * 100).round()}% used',
              style: t.bodySmall?.copyWith(color: s.overBudget ? c.bad : c.textSecondary),
            ),
          ),
          Text('Resets at midnight', style: t.bodySmall),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: InkButton(label: 'Split a bill', trailing: const Icon(Icons.call_split_rounded), onTap: () {})),
          const SizedBox(width: Space.sm),
          Expanded(child: InkButton(label: 'Add cash', trailing: const Icon(Icons.add_circle_rounded), onTap: () => showAddCashSheet(context))),
        ]),
      ]),
    );
  }
}

class _NeedsSplitCard extends StatelessWidget {
  const _NeedsSplitCard({required this.pending, required this.onTap});
  final PendingSplit pending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      semanticLabel: '${pending.payee}, ${formatInr(pending.amount)}, looks like a group bill. Split now.',
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.tile)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _Overlap(children: [
              _Disc(color: const Color(0xFFFFE3D6), child: const Text('RD', style: TextStyle(color: Color(0xFFB8430F), fontWeight: FontWeight.w700, fontSize: 12))),
              _Disc(color: c.brand, child: Icon(Icons.call_split_rounded, size: 17, color: c.onBrand)),
            ]),
            const Spacer(),
            Text('${pending.minutesAgo} min ago', style: t.bodySmall),
          ]),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: 'Your ${pending.payee} bill '),
              TextSpan(text: 'looks like a group bill.', style: TextStyle(color: c.brand)),
              const TextSpan(text: ' Split it to get back under budget.'),
            ]),
            style: t.titleMedium?.copyWith(height: 1.3),
          ),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(formatInr(pending.amount), style: t.titleLarge),
            const Spacer(),
            Text('Split now →', style: t.labelLarge?.copyWith(color: c.brand, fontSize: 14)),
          ]),
        ]),
      ),
    );
  }
}

class _Overlap extends StatelessWidget {
  const _Overlap({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36.0 + (children.length - 1) * 28,
      height: 42,
      child: Stack(children: [
        for (var i = 0; i < children.length; i++) Positioned(left: i * 28.0, top: 0, child: children[i]),
      ]),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: context.colors.surface, width: 3)),
      alignment: Alignment.center,
      child: child,
    );
  }
}

class _BalanceTile extends StatelessWidget {
  const _BalanceTile({required this.label, required this.amount, required this.incoming, required this.onTap});
  final String label;
  final Paise amount;
  final bool incoming;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      semanticLabel: '$label ${formatInr(amount)}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.tile)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: t.bodySmall)),
            Icon(incoming ? Icons.north_east_rounded : Icons.south_east_rounded, size: 17, color: incoming ? c.good : c.bad),
          ]),
          const SizedBox(height: 10),
          Text(formatInr(amount), style: t.titleLarge),
        ]),
      ),
    );
  }
}

class _ActivitySheet extends StatelessWidget {
  const _ActivitySheet({required this.items, required this.onViewAll});
  final List<ActivityItem> items;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 360),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4)))),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text('Activity', style: t.titleMedium)),
          TextButton(
            onPressed: onViewAll,
            style: TextButton.styleFrom(foregroundColor: c.brand, minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
            child: const Text('View all', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        ]),
        Text('Today', style: t.bodySmall),
        const SizedBox(height: Space.sm),
        for (final item in items) ...[_ActivityRow(item: item), const SizedBox(height: Space.sm)],
      ]),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.item});
  final ActivityItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final (Color bg, Color fg) = switch (item.tone) {
      ActivityTone.owedBack => (c.goodSoft, c.good),
      ActivityTone.unsplit || ActivityTone.merchantWarm => (const Color(0xFFFFE9DC), const Color(0xFFB8430F)),
      ActivityTone.merchantCool => (const Color(0xFFDEE8FF), const Color(0xFF2448B8)),
      ActivityTone.neutral => (c.surfaceMuted, c.textSecondary),
    };
    final amountColor = item.tone == ActivityTone.unsplit
        ? c.bad
        : item.amount > 0
            ? c.good
            : c.text;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(border: Border.all(color: c.borderSubtle), borderRadius: BorderRadius.circular(Radii.row)),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Text(item.mark, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.name, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 1),
            Text(item.subtitle, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: Space.sm),
        Text(
          formatInr(item.amount, signed: true),
          style: t.bodyLarge?.copyWith(color: amountColor, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ]),
    );
  }
}
