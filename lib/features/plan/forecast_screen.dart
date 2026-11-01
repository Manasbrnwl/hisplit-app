import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/plan.dart';
import '../../data/plan_providers.dart';
import '../../theme/tokens.dart';

/// Does the month survive, and if not, what has to give.
///
/// The screen's job is to be believed, so it shows its working: the balance
/// it started from, every claim against it, and the rate it projected. When
/// an input is missing it says which, rather than quietly guessing.
class ForecastScreen extends ConsumerWidget {
  const ForecastScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final summary = ref.watch(planSummaryProvider).value;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: const Text('The rest of the month'), backgroundColor: c.bg, scrolledUnderElevation: 0),
      body: summary == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, 8, Space.cardInset, 40),
              children: [
                _Verdict(summary: summary),
                const SizedBox(height: Space.sm),
                _Working(summary: summary),
                const SizedBox(height: Space.sm),
                if (summary.shortfall) _Trim(summary: summary),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 18, 8, 0),
                  child: Text(
                    'Hisplit never moves money. These are plans, not transfers.',
                    style: t.bodySmall?.copyWith(color: c.textTertiary),
                  ),
                ),
              ],
            ),
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.summary});
  final PlanSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final survives = summary.monthSurvives;

    final (title, body, tint) = switch (survives) {
      null => switch (summary.gap!) {
          PlanGap.noBalance => (
              'Nothing to forecast from',
              'No bank message has stated an account balance yet, so there is no starting point. '
                  'Hisplit will not invent one.',
              c.textSecondary,
            ),
          PlanGap.thinHistory => (
              'Not enough history yet',
              'A daily rate built on ${summary.daysOfHistory} ${summary.daysOfHistory == 1 ? 'day' : 'days'} '
                  'is noise. Hisplit waits for about ${PlanSummary.confidentDays} days before projecting.',
              c.textSecondary,
            ),
        },
      true => (
          'The month works',
          'Spending your usual ${formatInr(summary.averageDailySpend)} a day for the '
              '${summary.daysLeft} ${summary.daysLeft == 1 ? 'day' : 'days'} left, you finish on '
              '${formatInr(summary.projectedEndBalance ?? 0)} with everything paid.',
          c.good,
        ),
      false => (
          'You run short before the month ends',
          'Spending your usual ${formatInr(summary.averageDailySpend)} a day, you are '
              '${formatInr(-(summary.projectedEndBalance ?? 0))} short by the end. '
              'Your money is safe and nothing has gone wrong — this is a projection, and it changes '
              'the moment the plan does.',
          c.warn,
        ),
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: tint, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: t.titleMedium)),
        ]),
        const SizedBox(height: 10),
        Text(body, style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14, height: 1.45)),
      ]),
    );
  }
}

/// The working, line by line, so the verdict can be checked rather than
/// taken on faith.
class _Working extends StatelessWidget {
  const _Working({required this.summary});
  final PlanSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('How this was worked out', style: t.titleMedium),
        const SizedBox(height: 14),
        if (summary.balance != null)
          _Line(
            label: 'In ${summary.balanceAccount ?? 'your account'}',
            detail: 'from ${summary.balanceMessages} bank ${summary.balanceMessages == 1 ? 'message' : 'messages'}',
            amount: summary.balance!,
          ),
        if (summary.billsDue > 0)
          _Line(label: 'Bills due', detail: '${summary.billCount} this month', amount: -summary.billsDue),
        if (summary.goalsOwed > 0)
          _Line(label: 'Goals', detail: 'held back this month', amount: -summary.goalsOwed),
        if (summary.owedToFriends > 0) _Line(label: 'Owed to friends', detail: 'already agreed', amount: -summary.owedToFriends),
        const SizedBox(height: 8),
        Container(height: 1, color: c.borderSubtle),
        const SizedBox(height: 10),
        _Line(label: 'Free', detail: 'yours to spend', amount: summary.free ?? 0, strong: true),
        if (summary.projectedSpend != null) ...[
          const SizedBox(height: 10),
          _Line(
            label: 'Usual spending',
            detail: '${formatInr(summary.averageDailySpend)} a day × ${summary.daysLeft}',
            amount: -summary.projectedSpend!,
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: c.borderSubtle),
          const SizedBox(height: 10),
          _Line(label: 'Left at month end', detail: 'if nothing changes', amount: summary.projectedEndBalance ?? 0, strong: true),
        ],
        if (summary.expectedIncome > 0 || summary.couldComeBack > 0) ...[
          const SizedBox(height: 16),
          Text(
            'Not counted above',
            style: t.bodySmall?.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          if (summary.expectedIncome > 0)
            Text('${formatInr(summary.expectedIncome)} salary that usually lands this month.',
                style: t.bodySmall?.copyWith(color: c.textTertiary)),
          if (summary.couldComeBack > 0)
            Text('${formatInr(summary.couldComeBack)} friends owe you.', style: t.bodySmall?.copyWith(color: c.textTertiary)),
          const SizedBox(height: 4),
          Text(
            'Money that has not arrived is money you might not get, so the plan leaves it out.',
            style: t.bodySmall?.copyWith(color: c.textTertiary),
          ),
        ],
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.detail, required this.amount, this.strong = false});

  final String label;
  final String detail;
  final Paise amount;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: strong ? t.bodyLarge?.copyWith(fontWeight: FontWeight.w600) : t.bodyMedium),
            Text(detail, style: t.bodySmall?.copyWith(color: c.textTertiary)),
          ]),
        ),
        const SizedBox(width: 12),
        Text(
          formatInr(amount, signed: amount < 0),
          style: (strong ? t.bodyLarge : t.bodyMedium)?.copyWith(
            fontWeight: FontWeight.w600,
            color: amount < 0 ? c.textSecondary : c.text,
          ),
        ),
      ]),
    );
  }
}

/// The negative-peak playbook, as a card: what happened, the money is safe,
/// the one number that fixes it.
class _Trim extends StatelessWidget {
  const _Trim({required this.summary});
  final PlanSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(color: c.warnSoft, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('To make it fit', style: t.titleMedium?.copyWith(color: c.warn)),
        const SizedBox(height: 8),
        Text(
          'Take ${formatInr(summary.toTrim)} out of the plan — lower a goal for this month, or move a '
          'bill you can move. Nothing is overdrawn; the plan is simply promising more than the account holds.',
          style: t.bodyMedium?.copyWith(color: c.warn, fontSize: 14, height: 1.45),
        ),
      ]),
    );
  }
}
