import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/daily_stats.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/data/db/database.dart';

Txn _t(int id, int rs, DateTime at, {TxnDirection dir = TxnDirection.debit, TxnExclusion ex = TxnExclusion.none, int? share}) => Txn(
      id: id,
      amountPaise: rupees(rs),
      direction: dir,
      payee: 'P$id',
      category: SpendCategory.food.name,
      source: TxnSource.sms,
      exclusion: ex,
      occurredAt: at,
      splitState: SplitState.none,
      mySharePaise: share == null ? null : rupees(share),
      categoryByUser: false,
    );

void main() {
  final now = DateTime(2026, 10, 24, 21); // Saturday

  test('one bar per day, oldest first, counted spend only', () {
    final s = DailyStats.compute([
      _t(1, 300, DateTime(2026, 10, 24, 9)),
      _t(2, 2400, DateTime(2026, 10, 24, 13), share: 600), // only my share
      _t(3, 500, DateTime(2026, 10, 22, 8)),
      _t(4, 20000, DateTime(2026, 10, 23), ex: TxnExclusion.selfTransfer),
      _t(5, 450, DateTime(2026, 10, 23), dir: TxnDirection.credit),
      _t(6, 999, DateTime(2026, 10, 10)), // outside 7 days
    ], days: 7, budget: rupees(800), now: now);
    expect(s.days.length, 7);
    expect(s.days.first.day, DateTime(2026, 10, 18));
    expect(s.days.last.day, DateTime(2026, 10, 24));
    expect(s.days.last.amount, rupees(900));
    expect(s.days.last.count, 2);
    expect(s.total, rupees(1400));
    expect(s.average, rupees(200)); // 1400 / 7 days
    expect(s.highest!.day, DateTime(2026, 10, 24));
    expect(s.underBudget, 6); // only today (900) is over 800
    expect(s.noSpend, 5);
    expect(s.byWeekday[5], rupees(900)); // Saturday
    expect(s.byWeekday[3], rupees(500)); // Thursday
  });

  test('nothing spent', () {
    final s = DailyStats.compute(const [], days: 30, budget: rupees(1200), now: now);
    expect(s.total, 0);
    expect(s.highest, isNull);
    expect(s.noSpend, 30);
    expect(s.days.length, 30);
  });
}
