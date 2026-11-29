import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../core/plan.dart';
import '../../core/today.dart';
import '../../data/db/database.dart';
import '../../data/plan_providers.dart';
import '../../data/category_providers.dart';
import '../../core/warnings.dart';
import '../../data/providers.dart';
import '../../data/warnings_providers.dart';
import '../warnings/warnings_screen.dart';
import '../plan/commitment_bar.dart';
import '../bills/bills_screen.dart';
import '../privacy/privacy_screen.dart';
import '../settings/settings_screen.dart';
import '../../theme/tokens.dart';
import '../../widgets/category_disc.dart';
import '../../widgets/pressable.dart';
import '../alerts/alerts_sheet.dart';
import '../ledger/add_cash_sheet.dart';
import '../ledger/txn_detail_sheet.dart';
import '../payment_popup/live_payment_sheet.dart';
import '../split/split_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onOpenLedger, required this.onOpenPeople, required this.onOpenPlan});

  final VoidCallback onOpenLedger;
  final VoidCallback onOpenPeople;
  final VoidCallback onOpenPlan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final today = ref.watch(todaySummaryProvider);
    final month = ref.watch(monthLedgerProvider(DateTime(DateTime.now().year, DateTime.now().month))).value ?? const <Txn>[];
    final sync = ref.watch(smsSyncProvider);
    final perms = ref.watch(alertPermissionsProvider).value;
    final hasPeople = (ref.watch(peopleProvider).value ?? const []).isNotEmpty;
    final balances = ref.watch(balancesProvider).value ?? const <int, int>{};
    void openSplit([Txn? txn]) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SplitScreen(txn: txn)));

    return today.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Couldn\'t load today: $e')),
      data: (s) {
        // The headline prefers the plan's derived figure: it knows about
        // bills, goals and what the user owes, which a typed-in daily budget
        // never did. It falls back to the budget until a balance is known.
        final plan = ref.watch(planSummaryProvider).value;
        final safe = plan?.safeToSpendToday;
        final planned = safe != null;
        final over = planned ? plan!.shortfall : s.overBudget;
        final headline2 = switch ((planned, over)) {
          (true, true) => '${formatInr(plan!.toTrim)} more promised than you have.',
          (true, false) => '${formatInr(safe!)} safe to spend today.',
          (false, true) => '${formatInr(-s.left)} over today.',
          (false, false) => '${formatInr(s.left)} left for today.',
        };
        // Where the headline figure comes from. Two different answers to
        // "what can I spend today" sat side by side with nothing to tell
        // them apart: this one knows about bills, goals and what the user
        // owes, and the card below is the limit they set themselves.
        final basis = switch ((planned, over)) {
          (true, true) => 'Bills, goals and what you owe come to more than your balance.',
          (true, false) =>
            'Your balance less what is promised, over ${plan!.daysLeft} ${plan.daysLeft == 1 ? 'day' : 'days'} left.',
          (false, _) => 'Against the ${formatInr(s.budget)} daily budget you set.',
        };
        final owedToYou = balances.values.where((v) => v > 0).fold<int>(0, (a, v) => a + v);
        final youOwe = balances.values.where((v) => v < 0).fold<int>(0, (a, v) => a - v);
        final monthSpent = month.where((x) => x.direction == TxnDirection.debit && x.exclusion == TxnExclusion.none).fold<int>(0, (a, x) => a + x.effectivePaise);
        final monthIn = month.where((x) => x.direction == TxnDirection.credit && x.exclusion == TxnExclusion.none).fold<int>(0, (a, x) => a + x.amountPaise);

        return ListView(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 14, bottom: 120),
          children: [
            _Header(
              onPrivacy: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen())),
              onSettings: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screenPad, 20, Space.screenPad, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // The greeting used to be the loudest thing on the screen:
                // full white, the same size as the figure, with the money
                // underneath it in grey. The pleasantry is the one line here
                // that carries nothing, so it is the one that goes quiet.
                Text('${_greeting()},', style: t.bodyLarge?.copyWith(color: c.textSecondary)),
                const SizedBox(height: 2),
                Text(headline2, style: t.headlineMedium?.copyWith(color: over ? c.bad : c.text)),
                const SizedBox(height: 6),
                Text(basis, style: t.bodySmall?.copyWith(color: c.textSecondary)),
              ]),
            ),
            _BudgetCard(
              summary: s,
              onEdit: () => showAlertsSheet(context),
              onSplit: () => openSplit(s.splitSuggestion),
            ),
            if (s.splitSuggestion != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
                child: _SplitCard(
                  txn: s.splitSuggestion!,
                  onTap: () => s.splitSuggestion!.splitState == SplitState.pending ? openSplit(s.splitSuggestion) : showLivePaymentSheet(context, s.splitSuggestion!),
                ),
              ),
            if (perms != null && !perms.all && sync.access == SmsAccess.granted)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
                child: _AlertsPrompt(onTap: () => showAlertsSheet(context)),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
              child: _WarningsCard(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
              // People tiles only while there is a balance to show. Once
              // everyone is settled up, two tiles reading zero were holding
              // the best position on the screen and saying nothing.
              child: Row(children: hasPeople && (owedToYou > 0 || youOwe > 0)
                  ? [
                      Expanded(child: _Tile(label: 'Owed to you', amount: owedToYou, icon: Icons.north_east_rounded, iconColor: c.good, onTap: onOpenPeople)),
                      const SizedBox(width: Space.sm),
                      Expanded(child: _Tile(label: 'You owe', amount: youOwe, icon: Icons.south_east_rounded, iconColor: c.bad, onTap: onOpenPeople)),
                    ]
                  : [
                      Expanded(child: _Tile(label: 'This month', amount: monthSpent, icon: Icons.south_east_rounded, iconColor: c.bad, onTap: onOpenLedger)),
                      const SizedBox(width: Space.sm),
                      Expanded(child: _Tile(label: 'Money in', amount: monthIn, icon: Icons.north_east_rounded, iconColor: c.good, onTap: onOpenLedger)),
                    ]),
            ),
            if (plan != null && plan.promised > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
                child: _PlanCard(summary: plan, onTap: onOpenPlan),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
              child: BillsHomeCard(),
            ),
            const SizedBox(height: Space.sm),
            _ActivitySheet(rows: s.rows, smsOff: sync.access == SmsAccess.notGranted, onViewAll: onOpenLedger),
          ],
        );
      },
    );
  }

  static String _planDetail(PlanSummary p) => [
        if (p.billCount > 0) '${p.billCount} ${p.billCount == 1 ? 'bill' : 'bills'}',
        if (p.goalCount > 0) '${p.goalCount} ${p.goalCount == 1 ? 'goal' : 'goals'}',
        if (p.owedToFriends > 0) 'friends',
      ].join(' · ');


static String _greeting() {
  final h = DateTime.now().hour;

  if (h >= 5 && h < 12) {
    return 'Good morning';
  } else if (h >= 12 && h < 17) {
    return 'Good afternoon';
  } else if (h >= 17 && h < 21) {
    return 'Good evening';
  } else {
    return 'Good night';
  }
}

}

class _Header extends StatelessWidget {
  const _Header({required this.onPrivacy, required this.onSettings});
  final VoidCallback onPrivacy;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
      child: Row(children: [
        Text('Hisplit', style: t.titleMedium?.copyWith(fontSize: 19, letterSpacing: -0.5)),
        Container(width: 6, height: 6, margin: const EdgeInsets.only(left: 2, top: 8), decoration: BoxDecoration(color: c.brand, shape: BoxShape.circle)),
        const Spacer(),
        Pressable(
          semanticLabel: 'Settings, backup and export',
          onTap: onSettings,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                child: Icon(Icons.settings_outlined, size: 21, color: c.text),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Pressable(
          semanticLabel: 'Your privacy',
          onTap: onPrivacy,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                child: Icon(Icons.verified_user_outlined, size: 21, color: c.text),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.summary, required this.onEdit, required this.onSplit});
  final TodaySummary summary;
  final VoidCallback onEdit;
  final VoidCallback onSplit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = summary;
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
          child: Text(formatInr(s.spent)),
        ),
        const SizedBox(height: 16),
        Pressable(
          onTap: onEdit,
          semanticLabel: 'Daily budget ${formatInr(s.budget)}, edit',
          child: Row(children: [
            Text('Daily budget', style: t.bodyLarge),
            const SizedBox(width: 6),
            Icon(Icons.edit_outlined, size: 15, color: c.textSecondary),
            const Spacer(),
            Text(formatInr(s.budget), style: t.bodyLarge),
          ]),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 5,
          child: LayoutBuilder(builder: (context, box) {
            return Stack(alignment: Alignment.centerLeft, children: [
              Container(height: 3, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(3))),
              AnimatedContainer(
                duration: duration,
                curve: Motion.easeOut,
                width: box.maxWidth * s.used,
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
              // "71% used" restated the bar beside it and left the number
              // unexplained. Naming it as the user's own limit is what
              // separates it from the headline's answer above.
              s.overBudget
                  ? 'Over your own limit by ${formatInr(-s.left)}'
                  : '${formatInr(s.left)} left of your own limit',
              style: t.bodySmall?.copyWith(color: s.overBudget ? c.bad : c.textSecondary),
            ),
          ),
          Text('Resets at midnight', style: t.bodySmall),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: InkButton(label: 'Split a bill', trailing: const Icon(Icons.call_split_rounded), onTap: onSplit)),
          const SizedBox(width: Space.sm),
          Expanded(child: InkButton(label: 'Add cash', trailing: const Icon(Icons.add_circle_rounded), onTap: () => showAddCashSheet(context))),
        ]),
      ]),
    );
  }
}

class _SplitCard extends ConsumerWidget {
  const _SplitCard({required this.txn, required this.onTap});
  final Txn txn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cat = ref.watch(categoriesProvider).byId(txn.category);
    final pending = txn.splitState == SplitState.pending;
    final ago = DateTime.now().difference(txn.occurredAt);
    final when = ago.inMinutes < 60 ? '${ago.inMinutes.clamp(1, 59)} min ago' : DateFormat.jm().format(txn.occurredAt);

    return Pressable(
      onTap: onTap,
      semanticLabel: '${txn.payee}, ${formatInr(txn.amountPaise)}. ${pending ? 'Ready to split' : 'Looks like a group bill'}. Split now.',
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.tile)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            SizedBox(
              width: 74,
              height: 42,
              child: Stack(children: [
                CategoryDisc(category: cat, size: 34),
                Positioned(left: 32, child: _Disc(color: c.brand, child: Icon(Icons.call_split_rounded, size: 17, color: c.onBrand))),
              ]),
            ),
            const Spacer(),
            Text(when, style: t.bodySmall),
          ]),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(children: pending
                ? [
                    TextSpan(text: 'Your ${txn.payee} bill is '),
                    TextSpan(text: 'ready to split.', style: TextStyle(color: c.brand)),
                    const TextSpan(text: ' Pick who it was with.'),
                  ]
                : [
                    TextSpan(text: 'Your ${txn.payee} bill '),
                    TextSpan(text: 'looks like a group bill.', style: TextStyle(color: c.brand)),
                    const TextSpan(text: ' Split it to bring today back down.'),
                  ]),
            style: t.titleMedium?.copyWith(height: 1.3),
          ),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(formatInr(txn.amountPaise), style: t.titleLarge),
            const Spacer(),
            Text('Split now →', style: t.labelLarge?.copyWith(color: c.brand, fontSize: 14)),
          ]),
        ]),
      ),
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

/// One line for everything that is currently wrong, with a way in.
///
/// It shows the worst one and how many others there are, rather than
/// stacking six cards on the home screen: a home screen that shouts about
/// every setting is one people stop reading.
class _WarningsCard extends ConsumerWidget {
  const _WarningsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final all = ref.watch(warningsProvider);
    final top = Warnings.top(all);
    if (top == null) return const SizedBox.shrink();
    final (tint, ink) = switch (top.level) {
      WarnLevel.urgent => (c.badSoft, c.bad),
      WarnLevel.notable => (c.warnSoft, c.warn),
      WarnLevel.setup => (c.surfaceMuted, c.textSecondary),
    };

    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WarningsScreen())),
      semanticLabel: '${top.title}. Open everything that needs you.',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.tile),
          border: Border.all(color: c.borderSubtle),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
            child: Icon(Icons.priority_high_rounded, color: ink, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(top.title, style: t.bodyLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              // No count: this card is composed without the inbox scan the
              // warnings screen runs, so any total it gave would be one or
              // two short of the list it opens.
              Text('See everything that needs you', style: t.bodySmall?.copyWith(color: c.textSecondary)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.text),
        ]),
      ),
    );
  }
}

class _AlertsPrompt extends StatelessWidget {
  const _AlertsPrompt({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      semanticLabel: 'Get alerts as you pay. Set up.',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(Radii.tile)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.brand, shape: BoxShape.circle),
            child: Icon(Icons.bolt_rounded, color: c.onBrand, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Get alerts as you pay', style: t.bodyLarge),
              const SizedBox(height: 2),
              Text('A popup to split on the spot, and a nudge when you cross your budget.', style: t.bodySmall?.copyWith(color: c.text)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.text),
        ]),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.amount, required this.icon, required this.iconColor, required this.onTap});
  final String label;
  final Paise amount;
  final IconData icon;
  final Color iconColor;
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
          Row(children: [Expanded(child: Text(label, style: t.bodySmall)), Icon(icon, size: 17, color: iconColor)]),
          const SizedBox(height: 10),
          Text(formatInr(amount), style: t.titleLarge),
        ]),
      ),
    );
  }
}

class _ActivitySheet extends StatelessWidget {
  const _ActivitySheet({required this.rows, required this.smsOff, required this.onViewAll});
  final List<Txn> rows;
  final bool smsOff;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      // No drag handle and no minimum height. This is a section of a
      // scrolling page: the handle promised a sheet that could be pulled,
      // and the 360 floor padded three rows out with empty card.
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                smsOff ? 'Turn on SMS tracking from the Ledger to fill this in automatically.' : 'No payments yet today.',
                style: t.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        for (final r in rows) ...[_ActivityRow(txn: r), const SizedBox(height: Space.sm)],
      ]),
    );
  }
}

class _ActivityRow extends ConsumerWidget {
  const _ActivityRow({required this.txn});
  final Txn txn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cat = ref.watch(categoriesProvider).byId(txn.category);
    final excluded = txn.exclusion != TxnExclusion.none;
    final isCredit = txn.direction == TxnDirection.credit;
    final source = txn.source == TxnSource.manual ? 'Cash' : (txn.bank ?? 'Bank');
    final status = switch (txn.splitState) {
      SplitState.pending => 'ready to split',
      SplitState.split => 'your share of ${formatInr(txn.amountPaise)}',
      _ => txn.exclusion == TxnExclusion.repayment ? 'repayment' : (excluded ? 'not counted' : cat.name),
    };
    final amount = formatInr(isCredit ? txn.amountPaise : -txn.effectivePaise, signed: true);

    return Pressable(
      onTap: () => showTxnDetailSheet(context, txn),
      semanticLabel: '${txn.payee}, $amount, $status',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(border: Border.all(color: c.borderSubtle), borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          CategoryDisc(category: cat, excluded: excluded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(txn.payee, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 1),
              Text('$source · ${DateFormat.jm().format(txn.occurredAt)} · $status', style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: Space.sm),
          Text(
            amount,
            style: t.bodyLarge?.copyWith(color: excluded ? c.textSecondary : (isCredit ? c.good : c.text), fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ]),
      ),
    );
  }
}

/// A glance at the plan: what the month's money is divided into, and a way
/// through to change it.
class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.summary, required this.onTap});

  final PlanSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      semanticLabel: 'The plan: ${formatInr(summary.promised)} promised',
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Promised this month', style: t.bodySmall?.copyWith(color: c.textSecondary)),
                const SizedBox(height: 2),
                Text(formatInr(summary.promised), style: t.headlineSmall),
              ]),
            ),
            Text(HomeScreen._planDetail(summary), style: t.bodySmall?.copyWith(color: c.textSecondary)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
          ]),
          const SizedBox(height: 16),
          CommitmentBar(
            spent: summary.spentThisMonth,
            promised: summary.promised,
            free: summary.free ?? 0,
            spentShare: summary.spentShare,
            promisedShare: summary.promisedShare,
            freeShare: summary.freeShare,
          ),
        ]),
      ),
    );
  }
}
