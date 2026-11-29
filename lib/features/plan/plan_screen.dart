import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/envelopes.dart';
import '../../core/goals.dart';
import '../../core/money.dart';
import '../../core/plan.dart';
import '../../data/plan_providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';
import '../bills/bills_screen.dart';
import '../people/people_screen.dart';
import '../../widgets/motion.dart';
import '../ledger/ledger_screen.dart';
import 'commitment_bar.dart';
import 'envelope_sheet.dart';
import 'forecast_screen.dart';
import 'goal_sheets.dart';
import 'plan_controls.dart';

/// What this month's money is already promised to, and what is left.
///
/// The screen exists so the user can see and adjust their commitments. Every
/// limit on it was proposed from their own history, so it is complete before
/// they touch a control: setup here is editing, never entering.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  final _scroll = ScrollController();
  final _promisedKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Tapping a part of the bar goes to what that money actually is.
  void _openPart(MoneyPart part) {
    switch (part) {
      case MoneyPart.spent:
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LedgerScreen()));
      case MoneyPart.promised:
        final box = _promisedKey.currentContext;
        if (box != null) {
          Scrollable.ensureVisible(box, duration: const Duration(milliseconds: 420), curve: Motion.easeOut, alignment: 0.08);
        }
      case MoneyPart.free:
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ForecastScreen()));
    }
  }

  static const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final month = ref.watch(planMonthProvider);
    final summary = ref.watch(planSummaryProvider);
    final envelopes = ref.watch(envelopePlanProvider);
    final goals = ref.watch(goalsProvider).value ?? const GoalsSummary(goals: []);

    return ListView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 120),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
          child: Row(children: [
            Expanded(child: Text('Plan', style: t.headlineMedium)),
            Text(months[month.month - 1], style: t.bodyMedium?.copyWith(color: c.textSecondary)),
          ]),
        ),
        const SizedBox(height: 14),
        switch (summary) {
          AsyncValue(hasValue: true, :final value?) => _Loaded(summary: value, envelopes: envelopes, goals: goals, onTapPart: _openPart, promisedKey: _promisedKey),
          AsyncValue(hasError: true) => const _Problem(),
          _ => const _Skeleton(),
        },
      ],
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.summary, required this.envelopes, required this.goals, required this.onTapPart, required this.promisedKey});

  final PlanSummary summary;
  final AsyncValue<EnvelopePlan> envelopes;
  final GoalsSummary goals;
  final ValueChanged<MoneyPart> onTapPart;
  final GlobalKey promisedKey;

  @override
  Widget build(BuildContext context) {
    final plan = envelopes.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RiseIn(
        child: summary.gap == PlanGap.noBalance
            ? _NoBalanceCard(summary: summary)
            : _SafeToSpendCard(summary: summary, onTapPart: onTapPart),
      ),
      const SizedBox(height: Space.sm),
      RiseIn(delay: RiseIn.step(1), child: KeyedSubtree(key: promisedKey, child: _PromisedSection(summary: summary))),
      const SizedBox(height: 4),
      RiseIn(delay: RiseIn.step(2), child: _ForecastCard(summary: summary)),
      if (plan != null) RiseIn(delay: RiseIn.step(3), child: _EnvelopesSection(plan: plan, daysLeft: summary.daysLeft)),
      RiseIn(delay: RiseIn.step(4), child: _GoalsSection(goals: goals)),
      const Padding(
        padding: EdgeInsets.fromLTRB(Space.screenPad, 20, Space.screenPad, 0),
        child: _NeverMovesMoney(),
      ),
    ]);
  }
}

/// The headline. One number, with the bar that explains where the rest went.
class _SafeToSpendCard extends StatelessWidget {
  const _SafeToSpendCard({required this.summary, required this.onTapPart});
  final PlanSummary summary;
  final ValueChanged<MoneyPart> onTapPart;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final short = summary.shortfall;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(short ? 'Promised more than you have' : 'Safe to spend today', style: t.bodySmall?.copyWith(color: c.textSecondary)),
        const SizedBox(height: 2),
        CountUpMoney(
          amount: short ? summary.toTrim : (summary.safeToSpendToday ?? 0),
          style: t.displaySmall?.copyWith(color: short ? c.bad : c.text),
        ),
        const SizedBox(height: 2),
        Text(
          short
              ? 'Trim this much from the plan and the month works again.'
              : '${formatInr(summary.free ?? 0)} free over ${summary.daysLeft} ${summary.daysLeft == 1 ? 'day' : 'days'} left',
          style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 18),
        CommitmentBar(
          spent: summary.spentThisMonth,
          promised: summary.promised,
          free: summary.free ?? 0,
          spentShare: summary.spentShare,
          promisedShare: summary.promisedShare,
          freeShare: summary.freeShare,
          onTapPart: onTapPart,
        ),
        if (summary.balanceAt != null) ...[
          const SizedBox(height: 16),
          _Basis(summary: summary),
        ],
        const SizedBox(height: 12),
        Container(height: 1, color: c.borderSubtle),
        const SizedBox(height: 12),
        // Shown, never counted: people treat probable money as certain.
        // Tappable either way: when there is a figure it may be the wrong
        // one, and when there is none the user is the only one who knows.
        _Aside(
          text: summary.expectedIncome > 0
              ? summary.incomeIsStated
                  ? '${formatInr(summary.expectedIncome)} expected this month, your figure — not counted yet.'
                  : '${formatInr(summary.expectedIncome)} usually lands this month — not counted yet.'
              : 'Hisplit has not worked out what comes in. Tell it what you expect.',
          onTap: () => showIncomeSheet(context, current: summary.expectedIncome, inferred: !summary.incomeIsStated),
        ),
        if (summary.couldComeBack > 0)
          _Aside(text: '${formatInr(summary.couldComeBack)} could come back from friends — not counted.'),
      ]),
    );
  }
}

/// Where the number came from. Uncertainty is anxiety; saying the basis out
/// loud is cheaper than being trusted blindly and then being wrong.
class _Basis extends StatelessWidget {
  const _Basis({required this.summary});
  final PlanSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final at = summary.balanceAt!;
    final ago = DateTime.now().difference(at);
    final when = ago.inMinutes < 60
        ? '${ago.inMinutes} min ago'
        : ago.inHours < 24
            ? '${ago.inHours} h ago'
            : '${ago.inDays} ${ago.inDays == 1 ? 'day' : 'days'} ago';
    return Row(children: [
      Icon(Icons.account_balance_outlined, size: 14, color: c.textTertiary),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          '${formatInr(summary.balance ?? 0)} in ${summary.balanceAccount ?? 'your account'} · read $when',
          style: t.bodySmall?.copyWith(color: c.textTertiary),
        ),
      ),
    ]);
  }
}

class _Aside extends StatelessWidget {
  const _Aside({required this.text, this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final line = Row(children: [
      Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textSecondary))),
      if (onTap != null) ...[
        const SizedBox(width: 6),
        Icon(Icons.edit_outlined, size: 13, color: c.textTertiary),
      ],
    ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      // 44 high when it is a target, so the smallest control on the screen
      // is still one a thumb can hit.
      child: onTap == null
          ? line
          : Pressable(
              onTap: onTap,
              semanticLabel: text,
              child: SizedBox(height: 44, child: Align(alignment: Alignment.centerLeft, child: line)),
            ),
    );
  }
}

/// No bank message has ever carried a balance, so there is nothing honest to
/// put a number on. Say which account, rather than guessing.
class _NoBalanceCard extends StatelessWidget {
  const _NoBalanceCard({required this.summary});
  final PlanSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('No balance to plan against yet', style: t.titleMedium),
        const SizedBox(height: 6),
        Text(
          'None of your bank messages has stated an account balance. Hisplit would rather say so than '
          'put a number on a guess. It will start as soon as one does.',
          style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 16),
        Text('What is promised is still exact:', style: t.bodySmall?.copyWith(color: c.textSecondary)),
        const SizedBox(height: 6),
        Text(formatInr(summary.promised), style: t.headlineSmall),
      ]),
    );
  }
}

/// The three claims on the month, each one a tappable segment of the bar.
class _PromisedSection extends StatelessWidget {
  const _PromisedSection({required this.summary});
  final PlanSummary summary;

  @override
  Widget build(BuildContext context) {
    if (summary.promised == 0) return const SizedBox.shrink();
    return Column(children: [
      const _SectionTitle('Promised'),
      if (summary.billsDue > 0)
        _PromisedRow(
          icon: Icons.event_note_rounded,
          label: 'Bills',
          detail: '${summary.billCount} due this month',
          amount: summary.billsDue,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillsScreen())),
        ),
      if (summary.goalsOwed > 0)
        _PromisedRow(
          icon: Icons.flag_rounded,
          label: 'Goals',
          detail: '${summary.goalCount} ${summary.goalCount == 1 ? 'goal' : 'goals'} this month',
          amount: summary.goalsOwed,
          onTap: null,
        ),
      if (summary.owedToFriends > 0)
        _PromisedRow(
          icon: Icons.people_alt_rounded,
          label: 'Friends',
          detail: 'What you owe',
          amount: summary.owedToFriends,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PeopleScreen())),
        ),
    ]);
  }
}

class _PromisedRow extends StatelessWidget {
  const _PromisedRow({required this.icon, required this.label, required this.detail, required this.amount, this.onTap});

  final IconData icon;
  final String label;
  final String detail;
  final Paise amount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final row = Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: c.brandSoft, shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: c.brand),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            Text(detail, style: t.bodySmall?.copyWith(color: c.textSecondary)),
          ]),
        ),
        Text(formatInr(amount), style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
        if (onTap != null) ...[
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
        ],
      ]),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      child: onTap == null ? row : Pressable(onTap: onTap, semanticLabel: '$label, ${formatInr(amount)}', child: row),
    );
  }
}

/// Will the month survive? Refuses to answer when it cannot.
class _ForecastCard extends StatelessWidget {
  const _ForecastCard({required this.summary});
  final PlanSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    if (summary.gap == PlanGap.noBalance) return const SizedBox.shrink();

    final survives = summary.monthSurvives;
    final (title, body, tint) = switch (survives) {
      null => (
          'Not enough history to forecast',
          'Hisplit needs about a month of messages before it will project the rest of this one. '
              'It has ${summary.daysOfHistory} ${summary.daysOfHistory == 1 ? 'day' : 'days'}.',
          c.textSecondary,
        ),
      true => (
          'The month works',
          'At your usual ${formatInr(summary.averageDailySpend)} a day you end on '
              '${formatInr(summary.projectedEndBalance ?? 0)}.',
          c.good,
        ),
      false => (
          'You run out before the month is out',
          'At your usual ${formatInr(summary.averageDailySpend)} a day you are '
              '${formatInr(-(summary.projectedEndBalance ?? 0))} short. Your money is safe — this is a plan, not a debt.',
          c.warn,
        ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
      child: Pressable(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ForecastScreen())),
        semanticLabel: title,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.tile)),
          child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: tint, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(body, style: t.bodySmall?.copyWith(color: c.textSecondary)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
          ]),
        ),
      ),
    );
  }
}

class _EnvelopesSection extends ConsumerWidget {
  const _EnvelopesSection({required this.plan, required this.daysLeft});
  final EnvelopePlan plan;
  final int daysLeft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    if (plan.envelopes.isEmpty) {
      return Column(children: [
        _SectionTitle('Envelopes', action: 'Set a limit', onAction: () => showAddLimitSheet(context, plan)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
          child: Text(
            'Once a few payments have come in, Hisplit will propose a limit per category from what you '
            'actually spend. You can set one yourself before then.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textSecondary),
          ),
        ),
      ]);
    }
    return Column(children: [
      _SectionTitle(
        'Envelopes',
        trailing: plan.monthsOfHistory < EnvelopePlan.confidentMonths ? 'Estimated' : null,
        action: 'Set a limit',
        onAction: () => showAddLimitSheet(context, plan),
      ),
      const _CarryForwardCard(),
      for (final e in plan.envelopes)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
          child: EnvelopeTile(envelope: e, daysLeft: daysLeft),
        ),
    ]);
  }
}

/// Last month's limits, offered rather than applied.
///
/// Someone who tuned a plan in November should not retune it in December,
/// but copying their numbers forward without asking would also mean the
/// plan changed under them while they were not looking. So it is an offer,
/// it says exactly how many limits it would copy, and it stops appearing
/// the moment this month has limits of its own.
class _CarryForwardCard extends ConsumerStatefulWidget {
  const _CarryForwardCard();

  @override
  ConsumerState<_CarryForwardCard> createState() => _CarryForwardCardState();
}

class _CarryForwardCardState extends ConsumerState<_CarryForwardCard> {
  bool _busy = false;
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final offer = ref.watch(carryForwardOfferProvider).value ?? 0;
    if (offer == 0 || _dismissed) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.row)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("Use last month's limits", style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            offer == 1
                ? 'You set 1 limit last month. Copy it into this one?'
                : 'You set $offer limits last month. Copy them into this one?',
            style: t.bodySmall?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Pressable(
              onTap: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      await ref.read(planRepositoryProvider).carryForward(ref.read(planMonthProvider));
                      if (mounted) setState(() => _busy = false);
                    },
              semanticLabel: "Copy last month's limits",
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(Radii.button)),
                child: Text(_busy ? 'Copying…' : 'Copy them', style: t.labelLarge?.copyWith(color: c.onInk)),
              ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: () => setState(() => _dismissed = true),
              semanticLabel: 'Not this month',
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(child: Text('Not this month', style: t.bodyMedium?.copyWith(color: c.textSecondary))),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _GoalsSection extends ConsumerWidget {
  const _GoalsSection({required this.goals});
  final GoalsSummary goals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Column(children: [
      _SectionTitle('Goals', action: 'New goal', onAction: () => showAddGoalSheet(context)),
      if (goals.goals.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
          child: Text(
            // The footer already says Hisplit never moves money; saying it
            // twice in adjacent paragraphs reads as protesting too much.
            'A goal sets money aside in the plan, not in your bank.',
            style: t.bodySmall?.copyWith(color: c.textSecondary),
          ),
        ),
      for (final g in goals.goals)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
          child: GoalTile(goal: g),
        ),
    ]);
  }
}

class _NeverMovesMoney extends StatelessWidget {
  const _NeverMovesMoney();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.lock_outline_rounded, size: 14, color: c.textTertiary),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          'Hisplit never moves money. These are plans, not transfers.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textTertiary),
        ),
      ),
    ]);
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.action, this.onAction, this.trailing});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 22, Space.screenPad, 10),
      child: Row(children: [
        Text(text, style: t.titleMedium),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: c.warnSoft, borderRadius: BorderRadius.circular(8)),
            child: Text(trailing!, style: t.bodySmall?.copyWith(color: c.warn, fontWeight: FontWeight.w600)),
          ),
        ],
        const Spacer(),
        if (action != null)
          Pressable(
            onTap: onAction,
            semanticLabel: action,
            child: Text(action!, style: t.bodyMedium?.copyWith(color: c.brand, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget block(double height, {double inset = Space.cardInset}) => Container(
          margin: EdgeInsets.fromLTRB(inset, 0, inset, Space.sm),
          height: height,
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        );
    // Matches the real layout so nothing jumps when the numbers arrive.
    return Column(children: [block(196), block(66), block(66), block(74)]);
  }
}

class _Problem extends StatelessWidget {
  const _Problem();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
      child: Text(
        'The plan could not be worked out just now. Your ledger is untouched — pull down to try again.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.textSecondary),
      ),
    );
  }
}
