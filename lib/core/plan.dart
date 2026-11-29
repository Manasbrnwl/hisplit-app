import 'package:flutter/foundation.dart';

import '../data/db/database.dart';
import 'money.dart';
import 'month.dart';

/// Why the plan will not put a number on something.
///
/// A visible refusal buys more trust than a confident wrong figure, so these
/// are shown to the user in words, naming the missing input.
enum PlanGap {
  /// No bank message has ever reported a balance, so there is nothing to
  /// plan against.
  noBalance,

  /// Fewer than [PlanSummary.confidentDays] days of spending: an average
  /// daily rate built on a week is noise.
  thinHistory,
}

/// Everything the Plan screen and the Home headline are built from.
///
/// The arithmetic lives here, pure and tested, in the same way `split_math`
/// and `balances` keep the money maths out of widgets.
@immutable
class PlanSummary {
  const PlanSummary({
    required this.month,
    required this.now,
    required this.balance,
    required this.balanceAt,
    required this.balanceAccount,
    required this.balanceMessages,
    required this.billsDue,
    required this.billCount,
    required this.goalsOwed,
    required this.goalCount,
    required this.owedToFriends,
    required this.spentThisMonth,
    required this.expectedIncome,
    this.incomeIsStated = false,
    required this.couldComeBack,
    required this.averageDailySpend,
    required this.daysOfHistory,
  });

  final MonthKey month;
  final DateTime now;

  /// Latest balance any bank message reported, or null if none ever has.
  final Paise? balance;
  final DateTime? balanceAt;
  final String? balanceAccount; // "HDFC ••4821"
  /// How many messages the balance reading rests on — shown as the basis.
  final int balanceMessages;

  final Paise billsDue;
  final int billCount;
  final Paise goalsOwed;
  final int goalCount;
  final Paise owedToFriends;
  final Paise spentThisMonth;

  /// Income that usually arrives but has not. Shown, never counted.
  final Paise expectedIncome;

  /// True when [expectedIncome] is the figure the user gave rather than the
  /// one Hisplit inferred. The plan says which, because a number the app
  /// guessed and a number the user stated do not deserve the same trust.
  final bool incomeIsStated;

  /// What friends owe the user. Shown, never counted.
  final Paise couldComeBack;

  final Paise averageDailySpend;
  final int daysOfHistory;

  /// Below this, no projection is offered.
  static const confidentDays = 30;

  int get daysLeft => month.daysLeftOn(now);
  int get daysGone => month.daysGoneOn(now);

  /// Money already claimed by something. One word — "promised" — is used for
  /// this on every screen.
  Paise get promised => billsDue + goalsOwed + owedToFriends;

  /// What is genuinely free. Null when no balance is known.
  ///
  /// Expected income and money friends owe are deliberately **not** added:
  /// people treat probable money as certain and overspend against it, and
  /// the cost of being wrong here is the missed commitment this whole module
  /// exists to prevent.
  Paise? get free {
    final b = balance;
    return b == null ? null : b - promised;
  }

  /// The headline. Null when there is no balance to divide.
  Paise? get safeToSpendToday {
    final f = free;
    if (f == null) return null;
    return f <= 0 ? 0 : floorToRupee(f ~/ daysLeft);
  }

  /// Promised more than there is. The negative peak.
  bool get shortfall => (free ?? 0) < 0;

  /// How much must come out of the plan to clear a shortfall.
  Paise get toTrim => shortfall ? -free! : 0;

  /// Spending at the usual rate for the days left.
  Paise? get projectedSpend => daysOfHistory < confidentDays ? null : averageDailySpend * daysLeft;

  /// What is left at month end if nothing changes. Null when either input is
  /// missing — this is the figure the plan refuses to guess at.
  Paise? get projectedEndBalance {
    final f = free;
    final p = projectedSpend;
    // A projection built from a rounded daily average has no business
    // claiming paise precision.
    return f == null || p == null ? null : roundToRupee(f - p);
  }

  /// True when the month survives, false when it does not, null when the
  /// plan will not say.
  bool? get monthSurvives {
    final end = projectedEndBalance;
    return end == null ? null : end >= 0;
  }

  /// What the plan cannot answer, and why.
  PlanGap? get gap {
    if (balance == null) return PlanGap.noBalance;
    if (daysOfHistory < confidentDays) return PlanGap.thinHistory;
    return null;
  }

  /// Spending this much a day for the rest of the month ends level. Offered
  /// instead of a scolding when someone is over.
  Paise? get recoveryDaily {
    final f = free;
    if (f == null || f <= 0) return null;
    return floorToRupee(f ~/ daysLeft);
  }

  // ---- the commitment bar -------------------------------------------------
  // Spent | Promised | Free, as one divided whole. People grasp a divided
  // whole far faster than three separate numbers.

  Paise get barTotal {
    final f = free ?? 0;
    final total = spentThisMonth + promised + (f > 0 ? f : 0);
    return total <= 0 ? 1 : total; // never divide by zero
  }

  double get spentShare => spentThisMonth / barTotal;
  double get promisedShare => promised / barTotal;
  double get freeShare {
    final f = free ?? 0;
    return f > 0 ? f / barTotal : 0;
  }

  /// Real spending this month, the figure the bar's first segment shows.
  static Paise spentIn(List<Txn> rows, MonthKey month) {
    var total = 0;
    for (final t in rows) {
      if (t.direction != TxnDirection.debit || t.exclusion != TxnExclusion.none) continue;
      if (!month.contains(t.occurredAt)) continue;
      total += t.effectivePaise;
    }
    return total;
  }

  /// Average real spend per day over the trailing [window] days.
  static Paise averageDaily(List<Txn> rows, DateTime now, {int window = confidentDays}) {
    final from = DateTime(now.year, now.month, now.day).subtract(Duration(days: window - 1));
    var total = 0;
    for (final t in rows) {
      if (t.direction != TxnDirection.debit || t.exclusion != TxnExclusion.none) continue;
      if (t.occurredAt.isBefore(from) || t.occurredAt.isAfter(now)) continue;
      total += t.effectivePaise;
    }
    return roundToRupee(total ~/ window);
  }

  /// Days between the first and last real payment — how much history there
  /// is to reason from.
  static int historyDays(List<Txn> rows, DateTime now) {
    DateTime? first;
    for (final t in rows) {
      if (t.direction != TxnDirection.debit || t.exclusion != TxnExclusion.none) continue;
      if (first == null || t.occurredAt.isBefore(first)) first = t.occurredAt;
    }
    if (first == null) return 0;
    return now.difference(first).inDays + 1;
  }

  /// The salary-shaped credit: the median of the largest single credit in
  /// each of the last [lookBack] completed months.
  ///
  /// The largest credit, not the total, because a month's incoming money is
  /// a salary plus refunds and repayments, and only the salary recurs. Null
  /// unless it shows up in at least two months — income that happened once
  /// is not income the user can plan around.
  static Paise? inferMonthlyIncome(List<Txn> rows, {required MonthKey upTo, int lookBack = 3}) {
    final largest = <String, Paise>{};
    for (var m = upTo.previous, i = 0; i < lookBack; m = m.previous, i++) {
      largest[m.id] = 0;
    }
    for (final t in rows) {
      if (t.direction != TxnDirection.credit || t.exclusion != TxnExclusion.none) continue;
      final id = MonthKey.of(t.occurredAt).id;
      if (!largest.containsKey(id)) continue;
      if (t.amountPaise > largest[id]!) largest[id] = t.amountPaise;
    }
    final found = [for (final v in largest.values) if (v > 0) v]..sort();
    if (found.length < 2) return null;
    final mid = found.length ~/ 2;
    return found.length.isOdd ? found[mid] : (found[mid - 1] + found[mid]) ~/ 2;
  }

  /// The most recent balance any message reported, with the account it came
  /// from and how many readings back it up.
  static ({Paise amount, DateTime at, String? account, int messages})? latestBalance(List<Txn> rows) {
    Txn? latest;
    var messages = 0;
    for (final t in rows) {
      if (t.balanceAfterPaise == null) continue;
      messages++;
      if (latest == null || t.occurredAt.isAfter(latest.occurredAt)) latest = t;
    }
    if (latest == null) return null;
    final bank = latest.bank;
    final mask = latest.accountMask;
    final account = bank == null && mask == null ? null : [if (bank != null) bank, if (mask != null) '••$mask'].join(' ');
    return (amount: latest.balanceAfterPaise!, at: latest.occurredAt, account: account, messages: messages);
  }
}
