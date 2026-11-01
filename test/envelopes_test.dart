import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/envelopes.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/month.dart';
import 'package:hisplit/data/db/database.dart';

Txn _t(
  int id,
  int rs,
  DateTime at, {
  SpendCategory cat = SpendCategory.food,
  TxnDirection dir = TxnDirection.debit,
  TxnExclusion ex = TxnExclusion.none,
  int? share,
}) =>
    Txn(
      id: id,
      amountPaise: rupees(rs),
      direction: dir,
      payee: 'P$id',
      category: cat.name,
      source: TxnSource.sms,
      exclusion: ex,
      occurredAt: at,
      splitState: SplitState.none,
      mySharePaise: share == null ? null : rupees(share),
      categoryByUser: false,
    );

void main() {
  const nov = MonthKey(2026, 11);
  final now = DateTime(2026, 11, 10, 9);

  group('what counts against an envelope', () {
    test('only real spending, and only the user\'s own share', () {
      final rows = [
        _t(1, 300, DateTime(2026, 11, 2)),
        _t(2, 2400, DateTime(2026, 11, 3), share: 600), // split: my share only
        _t(3, 50000, DateTime(2026, 11, 4), ex: TxnExclusion.selfTransfer),
        _t(4, 1000, DateTime(2026, 11, 5), ex: TxnExclusion.cardBillPayment),
        _t(5, 700, DateTime(2026, 11, 6), dir: TxnDirection.credit),
        _t(6, 900, DateTime(2026, 10, 30)), // last month
      ];
      final spend = EnvelopePlan.spendByCategory(rows, nov);
      expect(spend[SpendCategory.food], rupees(900));
      expect(spend.length, 1);
    });
  });

  group('limits proposed from the user\'s own history', () {
    test('the median of completed months, rounded up to a round number', () {
      final rows = [
        // Aug ₹4,100 · Sep ₹2,000 · Oct ₹4,163 -> median ₹4,100 -> ₹4,100
        _t(1, 4100, DateTime(2026, 8, 5)),
        _t(2, 2000, DateTime(2026, 9, 5)),
        _t(3, 4163, DateTime(2026, 10, 5)),
      ];
      expect(EnvelopePlan.proposeLimits(rows, upTo: nov)[SpendCategory.food], rupees(4100));
    });

    test('one holiday does not set the travel budget: median beats mean', () {
      final rows = [
        _t(1, 1000, DateTime(2026, 8, 5), cat: SpendCategory.travel),
        _t(2, 1200, DateTime(2026, 9, 5), cat: SpendCategory.travel),
        _t(3, 60000, DateTime(2026, 10, 5), cat: SpendCategory.travel), // Goa
      ];
      // mean would be ₹20,733; the median is ₹1,200 -> rounded to ₹1,200
      expect(EnvelopePlan.proposeLimits(rows, upTo: nov)[SpendCategory.travel], rupees(1200));
    });

    test('a month with no data is skipped, not treated as a zero month', () {
      final rows = [
        _t(1, 3000, DateTime(2026, 9, 5)),
        _t(2, 3000, DateTime(2026, 10, 5)),
      ];
      // August is absent. If it counted as ₹0 the median would collapse.
      expect(EnvelopePlan.proposeLimits(rows, upTo: nov)[SpendCategory.food], rupees(3000));
    });

    test('the current month is never part of its own proposal', () {
      final rows = [
        _t(1, 2000, DateTime(2026, 10, 5)),
        _t(2, 99000, DateTime(2026, 11, 2)), // this month, huge
      ];
      expect(EnvelopePlan.proposeLimits(rows, upTo: nov)[SpendCategory.food], rupees(2000));
    });
  });

  group('building the month', () {
    test('a saved limit wins over a proposal and is not marked estimated', () {
      final rows = [
        _t(1, 4000, DateTime(2026, 8, 5)),
        _t(2, 4000, DateTime(2026, 9, 5)),
        _t(3, 4000, DateTime(2026, 10, 5)),
        _t(4, 2100, DateTime(2026, 11, 3)),
      ];
      final plan = EnvelopePlan.build(
        month: nov,
        history: rows,
        stored: {SpendCategory.food: (rupees(5000), true)},
        now: now,
      );
      final food = plan.envelopes.single;
      expect(food.limit, rupees(5000));
      expect(food.spent, rupees(2100));
      expect(food.left, rupees(2900));
      expect(food.userSet, isTrue);
      expect(food.estimated, isFalse);
    });

    test('thin history marks proposals estimated rather than passing a guess off as a plan', () {
      final rows = [
        _t(1, 3000, DateTime(2026, 10, 5)), // one completed month only
        _t(2, 500, DateTime(2026, 11, 2)),
      ];
      final plan = EnvelopePlan.build(month: nov, history: rows, stored: const {}, now: now);
      expect(plan.monthsOfHistory, 1);
      expect(plan.envelopes.single.estimated, isTrue);
    });

    test('a category the user has never budgeted still appears once spent on', () {
      final rows = [_t(1, 800, DateTime(2026, 11, 4), cat: SpendCategory.health)];
      final plan = EnvelopePlan.build(month: nov, history: rows, stored: const {}, now: now);
      final health = plan.envelopes.single;
      expect(health.category, SpendCategory.health);
      expect(health.limit, 0);
      expect(health.spent, rupees(800));
      expect(health.over, isTrue);
    });
  });

  group('state and pace', () {
    Envelope e(int limit, int spent) => Envelope(
          category: SpendCategory.food,
          limit: rupees(limit),
          spent: rupees(spent),
          userSet: true,
          estimated: false,
        );

    test('fine, tight and over are three states, not two', () {
      expect(e(1000, 500).state, EnvelopeState.fine);
      expect(e(1000, 800).state, EnvelopeState.tight); // 80% is where tight starts
      expect(e(1000, 1001).state, EnvelopeState.over);
    });

    test('a bar never overflows its track', () {
      expect(e(1000, 4000).used, 1.0);
      expect(e(0, 500).used, 1.0);
    });

    test('the daily pace stops being offered once nothing is left', () {
      expect(e(1000, 400).dailyPace(6), rupees(100));
      expect(e(1000, 1000).dailyPace(6), isNull);
      expect(e(1000, 1200).dailyPace(6), isNull);
    });
  });
}
