import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/goals.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/month.dart';

void main() {
  final now = DateTime(2026, 11, 10, 9);

  GoalProgress g({
    int target = 40000,
    int saved = 0,
    int savedThisMonth = 0,
    DateTime? due,
  }) =>
      GoalProgress(
        id: 1,
        name: 'Bike fund',
        target: rupees(target),
        targetDate: due ?? DateTime(2027, 3, 31),
        saved: rupees(saved),
        savedThisMonth: rupees(savedThisMonth),
        now: now,
      );

  group('the monthly claim', () {
    test('what is left, spread over the months left including this one', () {
      // ₹40,000 by March, nothing saved: Nov Dec Jan Feb Mar = 5 months
      final goal = g();
      expect(goal.monthsLeft, 5);
      expect(goal.perMonth, rupees(8000));
    });

    test('rounds up, so the last month is never short by a rupee', () {
      final goal = g(target: 10001, due: DateTime(2026, 12, 31)); // 2 months
      expect(goal.perMonth, rupees(5000.5));
    });

    test('what is already put aside this month reduces the claim', () {
      expect(g(savedThisMonth: 3000).owedThisMonth, rupees(5000));
    });

    test('saving more than the claim does not turn into a negative claim', () {
      expect(g(savedThisMonth: 20000).owedThisMonth, 0);
    });

    test('a finished goal claims nothing', () {
      final done = g(saved: 40000);
      expect(done.done, isTrue);
      expect(done.perMonth, 0);
      expect(done.owedThisMonth, 0);
      expect(done.progress, 1.0);
    });
  });

  group('honesty about dates', () {
    test('an overdue, unmet goal is not on track', () {
      final late = g(due: DateTime(2026, 9, 30), saved: 1000);
      expect(late.overdue, isTrue);
      expect(late.onTrack, isFalse);
    });

    test('the achievable month is worked out from the real rate, not the wish', () {
      // ₹40,000 left at ₹5,000 a month is 8 months: Nov + 7 = June 2027
      expect(g().achievableMonth(rupees(5000)), const MonthKey(2027, 6));
    });

    test('a rate that never gets there says so instead of inventing a date', () {
      expect(g().achievableMonth(0), isNull);
    });

    test('moving the date restates the monthly claim', () {
      // the same ₹40,000 over Nov 2026 – Dec 2027 is 14 months: ₹2,857.15,
      // rounded up so fourteen payments actually reach the target.
      expect(g().perMonthIfDue(const MonthKey(2027, 12)), 285715);
      expect(285715 * 14, greaterThanOrEqualTo(rupees(40000)));
    });
  });

  group('all goals together', () {
    test('the claim on this month is every unmet goal added up', () {
      final s = GoalsSummary.of([
        g(),
        GoalProgress(
          id: 2,
          name: 'Laptop',
          target: rupees(60000),
          targetDate: DateTime(2026, 12, 31),
          saved: rupees(30000),
          savedThisMonth: 0,
          now: now,
        ),
      ]);
      // bike ₹8,000 + laptop ₹30,000 over Nov–Dec = ₹15,000
      expect(s.owedThisMonth, rupees(23000));
    });

    test('soonest due first, finished goals last', () {
      final s = GoalsSummary.of([
        g(due: DateTime(2027, 6, 30)),
        GoalProgress(id: 2, name: 'Done', target: rupees(100), targetDate: DateTime(2026, 11, 30), saved: rupees(100), savedThisMonth: 0, now: now),
        GoalProgress(id: 3, name: 'Soon', target: rupees(500), targetDate: DateTime(2026, 12, 31), saved: 0, savedThisMonth: 0, now: now),
      ]);
      expect([for (final x in s.goals) x.name], ['Soon', 'Bike fund', 'Done']);
      expect(s.active.length, 2);
    });
  });
}
