import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/envelopes.dart';
import '../core/goals.dart';
import '../core/money.dart';
import '../core/month.dart';
import '../core/plan.dart';
import 'db/database.dart';
import 'plan_repository.dart';
import 'providers.dart';

final planRepositoryProvider = Provider<PlanRepository>((ref) => PlanRepository(ref.watch(databaseProvider)));

/// The month the plan is for. Calendar months, as chosen.
final planMonthProvider = Provider<MonthKey>((ref) => MonthKey.of(DateTime.now()));

/// Enough ledger to propose limits from (three completed months) plus the
/// month in progress.
final planLedgerProvider = StreamProvider<List<Txn>>((ref) {
  final month = ref.watch(planMonthProvider);
  var from = month;
  for (var i = 0; i < EnvelopePlan.confidentMonths + 1; i++) {
    from = from.previous;
  }
  return ref.watch(ledgerRepositoryProvider).watchRange(from.start, month.end);
});

final envelopeRowsProvider = StreamProvider<List<EnvelopeRow>>(
  (ref) => ref.watch(planRepositoryProvider).watchEnvelopes(ref.watch(planMonthProvider)),
);

final goalRowsProvider = StreamProvider<List<Goal>>((ref) => ref.watch(planRepositoryProvider).watchGoals());

final goalDepositRowsProvider = StreamProvider<List<GoalDeposit>>(
  (ref) => ref.watch(planRepositoryProvider).watchDeposits(),
);

final monthPlanRowProvider = StreamProvider<MonthPlan?>(
  (ref) => ref.watch(planRepositoryProvider).watchMonthPlan(ref.watch(planMonthProvider)),
);

/// Every category's limit and spend for the month, with limits proposed from
/// the user's own history wherever they have not set one.
/// Last month's user-set limits that this month does not already have.
///
/// Zero means there is nothing to offer: either last month was never tuned,
/// or this month already carries every limit it would copy. The Plan screen
/// shows the offer only while this is non-zero, so it disappears on its own
/// the moment it has been taken.
final carryForwardOfferProvider = StreamProvider<int>((ref) {
  final month = ref.watch(planMonthProvider);
  final repo = ref.watch(planRepositoryProvider);
  return repo.watchEnvelopes(month).asyncMap((_) => repo.carryForwardCount(month));
});

final envelopePlanProvider = Provider<AsyncValue<EnvelopePlan>>((ref) {
  final rows = ref.watch(planLedgerProvider);
  final stored = ref.watch(envelopeRowsProvider);
  return rows.whenData((history) {
    final saved = <String, (Paise, bool)>{
      for (final e in stored.value ?? const <EnvelopeRow>[]) e.category: (e.limitPaise, e.userSet),
    };
    return EnvelopePlan.build(
      month: ref.watch(planMonthProvider),
      history: history,
      stored: saved,
      now: DateTime.now(),
    );
  });
});

/// Goals with their deposits folded in.
final goalsProvider = Provider<AsyncValue<GoalsSummary>>((ref) {
  final goals = ref.watch(goalRowsProvider);
  final deposits = ref.watch(goalDepositRowsProvider);
  return goals.whenData((rows) {
    final now = DateTime.now();
    final month = MonthKey.of(now);
    final all = deposits.value ?? const <GoalDeposit>[];
    return GoalsSummary.of([
      for (final g in rows)
        if (g.archivedAt == null)
          GoalProgress(
            id: g.id,
            name: g.name,
            target: g.targetPaise,
            targetDate: g.targetDate,
            saved: all.where((d) => d.goalId == g.id).fold(0, (a, d) => a + d.amountPaise),
            savedThisMonth:
                all.where((d) => d.goalId == g.id && month.contains(d.at)).fold(0, (a, d) => a + d.amountPaise),
            now: now,
          ),
    ]);
  });
});

/// The whole plan: the headline number, what is promised, and the forecast.
final planSummaryProvider = Provider<AsyncValue<PlanSummary>>((ref) {
  final ledger = ref.watch(planLedgerProvider);
  final bills = ref.watch(billsProvider);
  final balances = ref.watch(balancesProvider);
  final goals = ref.watch(goalsProvider);
  final monthPlan = ref.watch(monthPlanRowProvider);

  return ledger.whenData((rows) {
    final now = DateTime.now();
    final month = ref.watch(planMonthProvider);

    // Unpaid bills that fall due before the month is out. Anything already
    // overdue is still owed, so it counts too.
    var billsDue = 0;
    var billCount = 0;
    for (final b in bills.value ?? const <Bill>[]) {
      if (b.status != BillStatus.due || !b.dueDate.isBefore(month.end)) continue;
      billsDue += b.minDuePaise ?? b.amountPaise;
      billCount++;
    }

    // Positive: they owe the user. Negative: the user owes them.
    var owedToFriends = 0;
    var couldComeBack = 0;
    for (final amount in (balances.value ?? const <int, Paise>{}).values) {
      if (amount < 0) owedToFriends += -amount;
      if (amount > 0) couldComeBack += amount;
    }

    final goalSummary = goals.value ?? const GoalsSummary(goals: []);
    final balance = PlanSummary.latestBalance(rows);
    final stated = monthPlan.value?.expectedIncomePaise ?? 0;

    return PlanSummary(
      month: month,
      now: now,
      balance: balance?.amount,
      balanceAt: balance?.at,
      balanceAccount: balance?.account,
      balanceMessages: balance?.messages ?? 0,
      billsDue: billsDue,
      billCount: billCount,
      goalsOwed: goalSummary.owedThisMonth,
      goalCount: goalSummary.active.length,
      owedToFriends: owedToFriends,
      spentThisMonth: PlanSummary.spentIn(rows, month),
      expectedIncome: stated > 0 ? stated : (PlanSummary.inferMonthlyIncome(rows, upTo: month) ?? 0),
      incomeIsStated: stated > 0,
      couldComeBack: couldComeBack,
      averageDailySpend: PlanSummary.averageDaily(rows, now),
      daysOfHistory: PlanSummary.historyDays(rows, now),
    );
  });
});
