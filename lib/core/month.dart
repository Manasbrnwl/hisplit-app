import 'package:flutter/foundation.dart';

/// A calendar month — the unit the plan is built in.
///
/// Calendar months, not a payday cycle: a cycle that moves with the salary
/// date is truer for salaried users but every comparison ("same as last
/// month") then has to explain itself. That trade can be revisited; the rest
/// of the plan only ever asks this type for its bounds.
@immutable
class MonthKey implements Comparable<MonthKey> {
  const MonthKey(this.year, this.month);

  factory MonthKey.of(DateTime d) => MonthKey(d.year, d.month);

  /// Reads the stored form, "2026-11". Falls back to [fallback] when the
  /// string is not a month, so a corrupt row can never crash the plan.
  factory MonthKey.parse(String s, {required MonthKey fallback}) {
    final parts = s.split('-');
    if (parts.length != 2) return fallback;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return fallback;
    return MonthKey(y, m);
  }

  final int year;
  final int month;

  /// How the month is stored, "2026-11".
  String get id => '$year-${month.toString().padLeft(2, '0')}';

  DateTime get start => DateTime(year, month);

  /// First instant of the next month: ranges are [start, end).
  DateTime get end => DateTime(year, month + 1);

  int get days => end.difference(start).inDays;

  MonthKey get previous => month == 1 ? MonthKey(year - 1, 12) : MonthKey(year, month - 1);
  MonthKey get next => month == 12 ? MonthKey(year + 1, 1) : MonthKey(year, month + 1);

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  /// Days remaining including today, so dividing by it never claims money is
  /// spendable on a day that has already gone. Always at least 1: a month's
  /// last day still has one day of spending in it.
  int daysLeftOn(DateTime now) {
    if (now.isBefore(start)) return days;
    if (!now.isBefore(end)) return 1;
    return (days - now.day + 1).clamp(1, days);
  }

  /// Days already elapsed, including today.
  int daysGoneOn(DateTime now) => days - daysLeftOn(now) + 1;

  /// Whole months from this one to [other], never negative.
  int monthsTo(MonthKey other) {
    final n = (other.year - year) * 12 + (other.month - month);
    return n < 0 ? 0 : n;
  }

  @override
  int compareTo(MonthKey other) => year == other.year ? month.compareTo(other.month) : year.compareTo(other.year);

  @override
  bool operator ==(Object other) => other is MonthKey && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => id;
}
