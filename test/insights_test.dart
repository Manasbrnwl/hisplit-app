import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/insights.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/data/db/database.dart';

Txn _txn(int id, int rupeesAmount, DateTime at, {
  TxnDirection direction = TxnDirection.debit,
  SpendCategory category = SpendCategory.food,
  TxnExclusion exclusion = TxnExclusion.none,
  int? myShare,
  String? bank,
  String? mask,
  TxnSource source = TxnSource.sms,
}) =>
    Txn(
      id: id,
      amountPaise: rupees(rupeesAmount),
      direction: direction,
      payee: 'Payee $id',
      category: category.name,
      source: source,
      bank: bank,
      accountMask: mask,
      exclusion: exclusion,
      occurredAt: at,
      splitState: SplitState.none,
      categoryByUser: false,
      mySharePaise: myShare == null ? null : rupees(myShare),
    );

void main() {
  final now = DateTime(2026, 10, 24, 21, 0); // a Saturday

  group('periods', () {
    test('week starts Monday, month on the 1st, 3 months two months back', () {
      expect(InsightsPeriod.week.start(now), DateTime(2026, 10, 19));
      expect(InsightsPeriod.month.start(now), DateTime(2026, 10));
      expect(InsightsPeriod.quarter.start(now), DateTime(2026, 8));
    });

    test('compares against the same stretch of last month', () {
      expect(InsightsPeriod.month.previous(now), (DateTime(2026, 9), DateTime(2026, 9, 24, 21)));
      // 31 March has no 31 Feb: stop at the end of February.
      expect(InsightsPeriod.month.previous(DateTime(2026, 3, 31, 9)), (DateTime(2026, 2), DateTime(2026, 3)));
      expect(InsightsPeriod.quarter.previous(now), isNull);
    });
  });

  test('summary: shares, categories, not counted, money in, previous', () {
    final s = InsightsSummary.compute(
      [
        _txn(1, 2400, DateTime(2026, 10, 20), myShare: 600), // split: only my share counts
        _txn(2, 300, DateTime(2026, 10, 21), category: SpendCategory.travel),
        _txn(3, 100, DateTime(2026, 10, 22)),
        _txn(4, 20000, DateTime(2026, 10, 22), exclusion: TxnExclusion.selfTransfer),
        _txn(5, 14210, DateTime(2026, 10, 23), exclusion: TxnExclusion.cardBillPayment),
        _txn(6, 450, DateTime(2026, 10, 23), direction: TxnDirection.credit),
        _txn(7, 600, DateTime(2026, 10, 23), direction: TxnDirection.credit, exclusion: TxnExclusion.repayment),
        _txn(8, 900, DateTime(2026, 9, 10)), // last month, before the same point
        _txn(9, 5000, DateTime(2026, 9, 28)), // last month, after the same point: not compared
      ],
      from: DateTime(2026, 10),
      previousFrom: DateTime(2026, 9),
      previousTo: DateTime(2026, 9, 24, 21),
    );
    expect(s.total, rupees(1000));
    expect(s.slices.map((x) => (x.category, x.amount)), [(SpendCategory.food, rupees(700)), (SpendCategory.travel, rupees(300))]);
    expect(s.slices.first.count, 2);
    expect(s.notCounted, rupees(34210));
    expect(s.notCountedCount, 2);
    expect(s.moneyIn, rupees(450));
    expect(s.previousTotal, rupees(900));
  });

  test('whole percents always add up to 100', () {
    expect(wholePercents([1, 1, 1]), [34, 33, 33]);
    expect(wholePercents([700, 300]), [70, 30]);
    expect(wholePercents([2, 1]).fold<int>(0, (a, b) => a + b), 100);
    expect(wholePercents([0, 0]), [0, 0]);
  });

  test('accounts: bank + last digits, cash separate, busiest first', () {
    final from = DateTime(2026, 10);
    final a = accountsSince([
      _txn(1, 83, DateTime(2026, 10, 24), bank: 'IndusInd', mask: '8361'),
      _txn(2, 60, DateTime(2026, 10, 24), bank: 'IndusInd', mask: '8361'),
      _txn(3, 1, DateTime(2026, 10, 24), bank: 'Federal', mask: '1234'),
      _txn(4, 200, DateTime(2026, 10, 24), bank: 'PNB', mask: '9876', direction: TxnDirection.credit),
      _txn(5, 1, DateTime(2026, 10, 24), source: TxnSource.manual),
      _txn(6, 500, DateTime(2026, 10, 24), bank: 'SBI', mask: '4321', exclusion: TxnExclusion.selfTransfer),
      _txn(7, 999, DateTime(2026, 9, 2), bank: 'PNB', mask: '9876'), // before the period
    ], from);
    // SBI only had a self-transfer: nothing counted, so no chip.
    expect(a.map((x) => x.account.label), ['IndusInd ••8361', 'Federal ••1234', 'PNB ••9876', 'Cash']);
    expect(a.first.spent, rupees(143));
    expect(a.first.count, 2);
    expect(a[2].moneyIn, rupees(200));
    expect(AccountRef.of(_txn(8, 1, from, bank: 'PNB', mask: '9876')), const AccountRef(bank: 'PNB', mask: '9876'));
  });
}
