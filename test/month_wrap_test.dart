import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/envelopes.dart';
import 'package:hisplit/core/goals.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/month.dart';
import 'package:hisplit/core/month_wrap.dart';

void main() {
  const nov = MonthKey(2026, 11);
  final now = DateTime(2026, 12, 1, 9);

  Envelope e(SpendCategory cat, int limit, int spent) => Envelope(
        category: cat,
        limit: rupees(limit),
        spent: rupees(spent),
        userSet: true,
        estimated: false,
      );

  EnvelopePlan withEnvelopes(List<Envelope> list) => EnvelopePlan(month: nov, envelopes: list, monthsOfHistory: 4);

  GoalsSummary withGoal({int target = 40000, int saved = 10000, DateTime? due}) => GoalsSummary.of([
        GoalProgress(
          id: 1,
          name: 'Bike fund',
          target: rupees(target),
          targetDate: due ?? DateTime(2027, 3, 31),
          saved: rupees(saved),
          savedThisMonth: 0,
          now: now,
        ),
      ]);

  test('reports what was kept, not what was overspent', () {
    final wrap = MonthWrap.compose(
      month: nov,
      envelopes: withEnvelopes([e(SpendCategory.food, 5000, 3000), e(SpendCategory.travel, 4000, 1880)]),
      goals: withGoal(),
      spent: rupees(4880),
    );
    expect(wrap.title, 'You kept ₹4,120 of your plan');
    expect(wrap.body, contains('₹4,880 spent against ₹9,000 planned.'));
  });

  test('ends on the goal ahead, not the month behind', () {
    final wrap = MonthWrap.compose(
      month: nov,
      envelopes: withEnvelopes([e(SpendCategory.food, 5000, 1000)]),
      goals: withGoal(due: DateTime(2027, 1, 31)),
      spent: rupees(1000),
    );
    // Dec and Jan remain
    expect(wrap.body, contains('Bike fund is 2 months away.'));
  });

  test('a month that went badly is stated plainly, once', () {
    final wrap = MonthWrap.compose(
      month: nov,
      envelopes: withEnvelopes([e(SpendCategory.food, 2000, 5000)]),
      goals: const GoalsSummary(goals: []),
      spent: rupees(5000),
    );
    expect(wrap.title, 'You went ₹3,000 past the plan');
    expect(wrap.body, contains('Food & dining went over.'));
    // No grade, no scolding, no exclamation.
    expect(wrap.title, isNot(contains('!')));
  });

  test('several categories over are counted, not listed', () {
    final wrap = MonthWrap.compose(
      month: nov,
      envelopes: withEnvelopes([e(SpendCategory.food, 1000, 2000), e(SpendCategory.travel, 1000, 2000)]),
      goals: const GoalsSummary(goals: []),
      spent: rupees(4000),
    );
    expect(wrap.body, contains('2 categories went over.'));
  });

  test('with no limits set it still says something true', () {
    final wrap = MonthWrap.compose(
      month: nov,
      envelopes: withEnvelopes(const []),
      goals: const GoalsSummary(goals: []),
      spent: rupees(1200),
    );
    expect(wrap.title, 'November, wrapped');
    expect(wrap.body, '₹1,200 spent in November.');
  });
}
