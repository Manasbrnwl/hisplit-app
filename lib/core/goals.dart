import 'package:flutter/foundation.dart';

import 'money.dart';
import 'month.dart';

/// A savings goal and where it stands.
///
/// Goals are **soft**. Hisplit never moves money — it cannot, and pretending
/// otherwise would be the one lie that breaks the whole app's premise. A goal
/// is a claim on the plan: it lowers what is safe to spend, and the user can
/// take it back in one tap without being warned at.
@immutable
class GoalProgress {
  const GoalProgress({
    required this.id,
    required this.name,
    required this.target,
    required this.targetDate,
    required this.saved,
    required this.savedThisMonth,
    required this.now,
  });

  final int id;
  final String name;
  final Paise target;
  final DateTime targetDate;

  /// Everything put towards it so far.
  final Paise saved;

  /// Of that, what landed in the current month — this is what the month's
  /// claim is measured against.
  final Paise savedThisMonth;

  final DateTime now;

  Paise get remaining => (target - saved).clamp(0, target);
  bool get done => remaining == 0;
  double get progress => target <= 0 ? 1 : (saved / target).clamp(0.0, 1.0);

  MonthKey get thisMonth => MonthKey.of(now);
  MonthKey get dueMonth => MonthKey.of(targetDate);

  /// Months left to save in, counting the current one. Always at least 1
  /// while the goal is unmet, so the monthly figure is never a division by
  /// zero and never silently infinite.
  int get monthsLeft => done ? 0 : thisMonth.monthsTo(dueMonth) + 1;

  /// What this month must hold back to stay on time.
  Paise get perMonth => done || monthsLeft <= 0 ? 0 : _ceilDiv(remaining, monthsLeft);

  /// What is still owed *this* month after what has already been put aside.
  /// This is the figure that reduces safe-to-spend.
  Paise get owedThisMonth => (perMonth - savedThisMonth).clamp(0, perMonth);

  /// The date has passed and the money is not there.
  bool get overdue => !done && dueMonth.compareTo(thisMonth) < 0;

  /// On time if what has been saved keeps pace with the months elapsed.
  bool get onTrack {
    if (done) return true;
    if (overdue) return false;
    return savedThisMonth >= perMonth;
  }

  /// When this goal actually lands if the user keeps putting aside
  /// [perMonthActual] a month. Null when that rate never gets there — said
  /// plainly beats a date that is a fiction.
  MonthKey? achievableMonth(Paise perMonthActual) {
    if (done) return thisMonth;
    if (perMonthActual <= 0) return null;
    final months = _ceilDiv(remaining, perMonthActual);
    var m = thisMonth;
    for (var i = 1; i < months; i++) {
      m = m.next;
    }
    return m;
  }

  /// Moving the date to [month] changes the monthly claim to this.
  Paise perMonthIfDue(MonthKey month) {
    final months = thisMonth.monthsTo(month) + 1;
    return done || months <= 0 ? 0 : _ceilDiv(remaining, months);
  }

  static Paise _ceilDiv(Paise a, int b) => b <= 0 ? 0 : (a + b - 1) ~/ b;
}

/// All goals together, as the plan sees them.
@immutable
class GoalsSummary {
  const GoalsSummary({required this.goals});

  final List<GoalProgress> goals; // soonest due first

  List<GoalProgress> get active => [for (final g in goals) if (!g.done) g];

  /// The claim every unmet goal makes on this month's money.
  Paise get owedThisMonth => goals.fold(0, (a, g) => a + g.owedThisMonth);

  Paise get totalSaved => goals.fold(0, (a, g) => a + g.saved);
  Paise get totalTarget => goals.fold(0, (a, g) => a + g.target);
  List<GoalProgress> get behind => [for (final g in goals) if (!g.onTrack) g];

  static GoalsSummary of(List<GoalProgress> goals) {
    final sorted = [...goals]..sort((a, b) {
        if (a.done != b.done) return a.done ? 1 : -1;
        return a.targetDate.compareTo(b.targetDate);
      });
    return GoalsSummary(goals: sorted);
  }
}
