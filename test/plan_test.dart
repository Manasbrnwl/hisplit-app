import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/month.dart';
import 'package:hisplit/core/plan.dart';
import 'package:hisplit/data/db/database.dart';

Txn _t(
  int id,
  int rs,
  DateTime at, {
  TxnDirection dir = TxnDirection.debit,
  TxnExclusion ex = TxnExclusion.none,
  int? balance,
  String? bank,
  String? mask,
}) =>
    Txn(
      id: id,
      amountPaise: rupees(rs),
      direction: dir,
      payee: 'P$id',
      category: SpendCategory.food.name,
      source: TxnSource.sms,
      exclusion: ex,
      occurredAt: at,
      splitState: SplitState.none,
      categoryByUser: false,
      balanceAfterPaise: balance == null ? null : rupees(balance),
      bank: bank,
      accountMask: mask,
    );

void main() {
  const nov = MonthKey(2026, 11); // 30 days
  final now = DateTime(2026, 11, 21, 9); // 10 days left, including today

  PlanSummary plan({
    int? balance = 50000,
    int bills = 6240,
    int goals = 8000,
    int friends = 1200,
    int spent = 20000,
    int avgDaily = 1000,
    int historyDays = 120,
  }) =>
      PlanSummary(
        month: nov,
        now: now,
        balance: balance == null ? null : rupees(balance),
        balanceAt: DateTime(2026, 11, 21, 7),
        balanceAccount: 'HDFC ••4821',
        balanceMessages: 23,
        billsDue: rupees(bills),
        billCount: 3,
        goalsOwed: rupees(goals),
        goalCount: 2,
        owedToFriends: rupees(friends),
        spentThisMonth: rupees(spent),
        expectedIncome: rupees(52000),
        couldComeBack: rupees(1200),
        averageDailySpend: rupees(avgDaily),
        daysOfHistory: historyDays,
      );

  group('the headline number', () {
    test('free money is the balance less everything already promised', () {
      final p = plan();
      expect(p.promised, rupees(15440)); // 6240 + 8000 + 1200
      expect(p.free, rupees(34560));
    });

    test('spread over the days left, including today', () {
      expect(plan().daysLeft, 10);
      expect(plan().safeToSpendToday, rupees(3456));
    });

    test('expected salary is shown but never counted', () {
      final p = plan();
      expect(p.expectedIncome, rupees(52000));
      // ₹52,000 landing would change everything; it is not in `free`.
      expect(p.free, rupees(34560));
    });

    test('money friends owe is shown but never counted', () {
      // `couldComeBack` is ₹1,200 and is absent from `free`; what the user
      // *owes* a friend is subtracted, because that one is certain.
      final p = plan(friends: 0);
      expect(p.couldComeBack, rupees(1200));
      expect(p.free, rupees(35760));
    });

    test('paise are dropped, downwards, so it never overstates', () {
      // ₹34,560.99 free over 10 days is ₹3,456.09 a day. The figure is read
      // at a glance, so it rounds down to the rupee instead of showing paise.
      final p = PlanSummary(
        month: nov,
        now: now,
        balance: rupees(50000) + 99,
        balanceAt: null,
        balanceAccount: null,
        balanceMessages: 1,
        billsDue: rupees(6240),
        billCount: 3,
        goalsOwed: rupees(8000),
        goalCount: 2,
        owedToFriends: rupees(1200),
        spentThisMonth: 0,
        expectedIncome: 0,
        couldComeBack: 0,
        averageDailySpend: 0,
        daysOfHistory: 120,
      );
      expect(p.free, rupees(34560) + 99);
      expect(p.safeToSpendToday, rupees(3456));
    });

    test('on the last day of the month the number is still a whole day', () {
      final p = PlanSummary(
        month: nov,
        now: DateTime(2026, 11, 30, 23),
        balance: rupees(1000),
        balanceAt: null,
        balanceAccount: null,
        balanceMessages: 1,
        billsDue: 0,
        billCount: 0,
        goalsOwed: 0,
        goalCount: 0,
        owedToFriends: 0,
        spentThisMonth: 0,
        expectedIncome: 0,
        couldComeBack: 0,
        averageDailySpend: 0,
        daysOfHistory: 120,
      );
      expect(p.daysLeft, 1);
      expect(p.safeToSpendToday, rupees(1000));
    });
  });

  group('the shortfall — the negative peak', () {
    test('promised more than there is, and what to trim to fix it', () {
      final p = plan(balance: 10000); // ₹10,000 against ₹15,440 promised
      expect(p.shortfall, isTrue);
      expect(p.free, rupees(-5440));
      expect(p.toTrim, rupees(5440));
      expect(p.safeToSpendToday, 0); // never negative
      expect(p.recoveryDaily, isNull); // nothing honest to offer yet
    });

    test('with money left, a recovery pace is offered instead of a scolding', () {
      expect(plan().recoveryDaily, rupees(3456));
    });
  });

  group('the plan refuses rather than guesses', () {
    test('no balance ever reported: no number at all, and it says why', () {
      final p = plan(balance: null);
      expect(p.gap, PlanGap.noBalance);
      expect(p.free, isNull);
      expect(p.safeToSpendToday, isNull);
      expect(p.monthSurvives, isNull);
    });

    test('too little history: the projection abstains even though the balance is known', () {
      final p = plan(historyDays: 12);
      expect(p.gap, PlanGap.thinHistory);
      expect(p.safeToSpendToday, rupees(3456)); // a fact, still offered
      expect(p.projectedSpend, isNull); // a projection, withheld
      expect(p.monthSurvives, isNull);
    });

    test('with enough history it will commit to an answer', () {
      final p = plan();
      expect(p.gap, isNull);
      expect(p.projectedSpend, rupees(10000)); // ₹1,000 × 10 days
      expect(p.projectedEndBalance, rupees(24560));
      expect(p.monthSurvives, isTrue);
    });

    test('and it will say no when the answer is no', () {
      final p = plan(avgDaily: 5000);
      expect(p.projectedSpend, rupees(50000));
      expect(p.monthSurvives, isFalse);
    });
  });

  group('the commitment bar', () {
    test('spent, promised and free divide one whole', () {
      final p = plan();
      final sum = p.spentShare + p.promisedShare + p.freeShare;
      expect(sum, closeTo(1.0, 0.0001));
    });

    test('a shortfall leaves no free segment', () {
      final p = plan(balance: 10000);
      expect(p.freeShare, 0);
      expect(p.spentShare + p.promisedShare, closeTo(1.0, 0.0001));
    });
  });

  group('reading the ledger', () {
    test('the latest reported balance wins, and the basis is counted', () {
      final b = PlanSummary.latestBalance([
        _t(1, 100, DateTime(2026, 11, 2), balance: 60000, bank: 'HDFC', mask: '4821'),
        _t(2, 100, DateTime(2026, 11, 20), balance: 50000, bank: 'HDFC', mask: '4821'),
        _t(3, 100, DateTime(2026, 11, 10)), // no balance in this message
      ])!;
      expect(b.amount, rupees(50000));
      expect(b.at, DateTime(2026, 11, 20));
      expect(b.account, 'HDFC ••4821');
      expect(b.messages, 2);
    });

    test('no balance anywhere in the ledger', () {
      expect(PlanSummary.latestBalance([_t(1, 100, DateTime(2026, 11, 2))]), isNull);
    });

    test('the average ignores transfers, card bills and credits', () {
      final rows = [
        _t(1, 15000, DateTime(2026, 11, 20)),
        _t(2, 99000, DateTime(2026, 11, 19), ex: TxnExclusion.selfTransfer),
        _t(3, 99000, DateTime(2026, 11, 18), dir: TxnDirection.credit),
        _t(4, 15000, DateTime(2026, 11, 17)),
      ];
      expect(PlanSummary.averageDaily(rows, now, window: 30), rupees(1000));
    });

    test('the salary is the recurring largest credit, not the total in', () {
      final rows = [
        _t(1, 52000, DateTime(2026, 8, 1), dir: TxnDirection.credit),
        _t(2, 300, DateTime(2026, 8, 9), dir: TxnDirection.credit), // a refund
        _t(3, 52000, DateTime(2026, 9, 1), dir: TxnDirection.credit),
        _t(4, 9000, DateTime(2026, 9, 14), dir: TxnDirection.credit), // a friend
        _t(5, 54000, DateTime(2026, 10, 1), dir: TxnDirection.credit),
      ];
      expect(PlanSummary.inferMonthlyIncome(rows, upTo: nov), rupees(52000));
    });

    test('money that arrived once is not an income to plan around', () {
      final rows = [_t(1, 52000, DateTime(2026, 10, 1), dir: TxnDirection.credit)];
      expect(PlanSummary.inferMonthlyIncome(rows, upTo: nov), isNull);
    });

    test('history is measured from the first real payment', () {
      final rows = [
        _t(1, 100, DateTime(2026, 10, 2)),
        _t(2, 100, DateTime(2026, 11, 20)),
      ];
      expect(PlanSummary.historyDays(rows, now), 51);
    });
  });
}
