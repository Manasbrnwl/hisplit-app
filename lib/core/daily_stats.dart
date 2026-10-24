import 'package:flutter/foundation.dart';

import '../data/db/database.dart';
import 'money.dart';

@immutable
class DaySpend {
  const DaySpend(this.day, this.amount, this.count);
  final DateTime day; // midnight
  final Paise amount; // counted, the user's share
  final int count;
}

/// Day-by-day spending over the last [days] days, today included.
@immutable
class DailyStats {
  const DailyStats({
    required this.days,
    required this.total,
    required this.average,
    required this.highest,
    required this.underBudget,
    required this.noSpend,
    required this.byWeekday,
  });

  /// Oldest first, one entry per calendar day, zero-spend days included.
  final List<DaySpend> days;
  final Paise total;

  /// Per calendar day in the range (no-spend days count), so it compares to a daily budget.
  final Paise average;
  final DaySpend? highest; // null when nothing was spent
  final int underBudget; // days at or under budget
  final int noSpend;

  /// Average spend per Monday..Sunday (index 0 = Monday) over the range.
  final List<Paise> byWeekday;

  static DailyStats compute(List<Txn> rows, {required int days, required Paise budget, DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final start = DateTime(today.year, today.month, today.day - (days - 1));
    final sums = List<int>.filled(days, 0);
    final counts = List<int>.filled(days, 0);

    for (final t in rows) {
      if (t.direction != TxnDirection.debit || t.exclusion != TxnExclusion.none) continue;
      final d = DateTime(t.occurredAt.year, t.occurredAt.month, t.occurredAt.day);
      // Calendar-day index, safe across daylight-saving style hour shifts.
      final i = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
      if (i < 0 || i >= days) continue;
      sums[i] += t.effectivePaise;
      counts[i]++;
    }

    final list = [for (var i = 0; i < days; i++) DaySpend(DateTime(start.year, start.month, start.day + i), sums[i], counts[i])];
    final total = sums.fold<int>(0, (a, b) => a + b);
    DaySpend? highest;
    for (final d in list) {
      if (d.amount > 0 && (highest == null || d.amount > highest.amount)) highest = d;
    }

    final wdSum = List<int>.filled(7, 0);
    final wdN = List<int>.filled(7, 0);
    for (final d in list) {
      wdSum[d.day.weekday - 1] += d.amount;
      wdN[d.day.weekday - 1]++;
    }

    return DailyStats(
      days: list,
      total: total,
      average: (total / days).round(),
      highest: highest,
      underBudget: list.where((d) => d.amount <= budget).length,
      noSpend: list.where((d) => d.amount == 0).length,
      byWeekday: [for (var i = 0; i < 7; i++) wdN[i] == 0 ? 0 : (wdSum[i] / wdN[i]).round()],
    );
  }
}
