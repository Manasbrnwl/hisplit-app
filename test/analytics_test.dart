import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/analytics.dart';
import 'package:hisplit/core/insights.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/pay_type.dart';
import 'package:hisplit/data/db/database.dart';

final _now = DateTime(2026, 11, 29, 12);

Txn _t(
  int id, {
  required int rs,
  required DateTime at,
  String payee = 'Shop',
  String category = 'food',
  String? bank = 'HDFC',
  String? mask = '4821',
  String? vpa,
  String? sms = 'A/c X4821 debited INR 100 to SHOP on 01-11-26',
  TxnSource source = TxnSource.sms,
  TxnDirection dir = TxnDirection.debit,
  TxnExclusion ex = TxnExclusion.none,
  int? share,
}) =>
    Txn(
      id: id,
      amountPaise: rupees(rs),
      direction: dir,
      payee: payee,
      category: category,
      bank: bank,
      accountMask: mask,
      vpa: vpa,
      rawSms: sms,
      source: source,
      exclusion: ex,
      occurredAt: at,
      splitState: SplitState.none,
      mySharePaise: share == null ? null : rupees(share),
      categoryByUser: false,
    );

void main() {
  group('reading the instrument out of the message', () {
    test('a card message is a card, however it is worded', () {
      for (final body in [
        'INR 83.00 spent on IndusInd Card XX8361 on 24-10-2026',
        'Rs.1,578.06 spent on your SBI Credit Card ending 7042 at SSFilling',
        'Your debit card was used for INR 500',
        'Txn of Rs 200 on card no. XX1234',
      ]) {
        expect(payTypeOf(_t(1, rs: 1, at: _now, sms: body)), PayType.card, reason: body);
      }
    });

    test('a card on UPI counts as a card, because that is the bill that follows', () {
      const body = 'INR 60.00 spent on IndusInd Card XX8361 UPI Ref 429812349999';
      expect(payTypeOf(_t(1, rs: 1, at: _now, sms: body)), PayType.card);
    });

    test('UPI by name, by VPA on the row, or by the id in the text', () {
      expect(payTypeOf(_t(1, rs: 1, at: _now, sms: 'A/c debited by UPI Ref 1234')), PayType.upi);
      expect(payTypeOf(_t(1, rs: 1, at: _now, sms: 'Sent Rs.10 to name@okhdfcbank')), PayType.upi);
      expect(
        payTypeOf(_t(1, rs: 1, at: _now, sms: 'A/c X4821 debited INR 60', vpa: 'shop@ybl')),
        PayType.upi,
        reason: 'a UPI id on the row is evidence even when the sentence does not say so',
      );
    });

    test('a plain account debit is the account', () {
      expect(payTypeOf(_t(1, rs: 1, at: _now, sms: 'A/c X6150 debited INR 635.00 Dt 22-10-26')), PayType.bank);
    });

    test('something the user typed is cash, whatever else is on the row', () {
      expect(payTypeOf(_t(1, rs: 1, at: _now, source: TxnSource.manual, sms: null)), PayType.cash);
    });

    test('a row with no message falls back to what it does carry', () {
      expect(payTypeOf(_t(1, rs: 1, at: _now, sms: null, vpa: 'a@b')), PayType.upi);
      expect(payTypeOf(_t(1, rs: 1, at: _now, sms: null)), PayType.bank);
      expect(payTypeOf(_t(1, rs: 1, at: _now, sms: null, bank: null, mask: null)), PayType.unknown);
    });
  });

  group('what the breakdown counts', () {
    final rows = [
      _t(1, rs: 300, at: DateTime(2026, 11, 20), category: 'food', payee: 'Rose Dining'),
      _t(2, rs: 200, at: DateTime(2026, 11, 21), category: 'travel', payee: 'Ola'),
      _t(3, rs: 1000, at: DateTime(2026, 11, 22), category: 'food', payee: 'Rose Dining', share: 250),
      _t(4, rs: 5000, at: DateTime(2026, 11, 23), ex: TxnExclusion.selfTransfer, payee: 'Self'),
      _t(5, rs: 900, at: DateTime(2026, 11, 24), dir: TxnDirection.credit, payee: 'Salary'),
    ];

    AnalyticsResult run([AnalyticsFilter f = const AnalyticsFilter()]) =>
        AnalyticsResult.compute(rows, filter: f, now: _now);

    test('a split bill costs the user their share, not the whole tab', () {
      expect(run().total, rupees(300 + 200 + 250));
      expect(run().count, 3);
    });

    test('money set aside is reported rather than hidden', () {
      final r = run();
      expect(r.notCounted, rupees(5000));
      expect(r.notCountedCount, 1);
      expect(r.total, isNot(contains(rupees(5000))));
    });

    test('money in is kept separate from money out', () {
      expect(run().moneyIn, rupees(900));
    });

    test('categories rank biggest first and use the share', () {
      final cats = run().byCategory;
      expect(cats.map((b) => b.key), ['food', 'travel']);
      expect(cats.first.amount, rupees(550));
      expect(cats.first.count, 2);
    });

    test('merchants rank the same way', () {
      expect(run().byMerchant.first.key, 'Rose Dining');
      expect(run().byMerchant.first.amount, rupees(550));
    });

    test('days come back oldest first, so a chart reads left to right', () {
      expect(run().byDay.map((b) => b.key.day), [20, 21, 22]);
    });

    test('percentages are of the counted total', () {
      final r = run();
      expect(r.percentOf(rupees(375)), 50);
      expect(r.percentOf(0), 0);
    });
  });

  group('filters compose', () {
    final rows = [
      _t(1, rs: 300, at: DateTime(2026, 11, 20), category: 'food', sms: 'spent on HDFC Card XX4821'),
      _t(2, rs: 200, at: DateTime(2026, 11, 20), category: 'food', sms: 'A/c X4821 debited by UPI Ref 9'),
      _t(3, rs: 400, at: DateTime(2026, 11, 20), category: 'travel', sms: 'spent on HDFC Card XX4821'),
      _t(4, rs: 700, at: DateTime(2026, 9, 1), category: 'food', sms: 'spent on HDFC Card XX4821'),
      _t(5, rs: 500, at: DateTime(2026, 11, 20), category: 'food', bank: 'PNB', mask: '6150', sms: 'spent on PNB Card XX6150'),
    ];

    AnalyticsResult run(AnalyticsFilter f) => AnalyticsResult.compute(rows, filter: f, now: _now);

    test('nothing set is the whole period', () {
      expect(run(const AnalyticsFilter()).count, 4, reason: 'September is outside this month');
    });

    test('category and pay type narrow together, not separately', () {
      final r = run(const AnalyticsFilter(category: 'food', payType: PayType.card));
      expect(r.total, rupees(800), reason: 'HDFC card food plus PNB card food, no UPI and no travel');
      expect(r.count, 2);
    });

    test('adding the account narrows it again', () {
      final r = run(AnalyticsFilter(
        category: 'food',
        payType: PayType.card,
        account: const AccountRef(bank: 'HDFC', mask: '4821'),
      ));
      expect(r.total, rupees(300));
      expect(r.count, 1);
    });

    test('a wider period lets the older payment back in', () {
      // Three food payments fall in November and one in September.
      expect(run(const AnalyticsFilter(category: 'food')).count, 3);
      expect(run(const AnalyticsFilter(period: AnalyticsPeriod.quarter, category: 'food')).count, 4);
      expect(run(const AnalyticsFilter(period: AnalyticsPeriod.all, category: 'food')).count, 4);
    });

    test('a merchant is an exact payee', () {
      expect(run(const AnalyticsFilter(merchant: 'Shop')).count, 4);
      expect(run(const AnalyticsFilter(merchant: 'Nobody')).count, 0);
    });

    test('how many narrowings are on, so they can all be dropped at once', () {
      expect(const AnalyticsFilter().activeCount, 0);
      expect(const AnalyticsFilter().isWide, isTrue);
      expect(const AnalyticsFilter(category: 'food', payType: PayType.card).activeCount, 2);
      expect(const AnalyticsFilter(period: AnalyticsPeriod.year).isWide, isTrue,
          reason: 'a period is always set, so it is not a narrowing to drop');
    });

    test('clearing one leaves the others alone', () {
      const f = AnalyticsFilter(category: 'food', payType: PayType.card, merchant: 'Shop');
      final g = f.copyWith(clearCategory: true);
      expect(g.category, isNull);
      expect(g.payType, PayType.card);
      expect(g.merchant, 'Shop');
    });
  });

  group('periods', () {
    test('this month starts on the first', () {
      expect(AnalyticsPeriod.month.startOn(_now), DateTime(2026, 11));
    });

    test('this week starts on Monday', () {
      // 29 Nov 2026 is a Sunday, so the week began on the 23rd.
      expect(AnalyticsPeriod.week.startOn(_now), DateTime(2026, 11, 23));
    });

    test('three months counts this one and the two before it', () {
      expect(AnalyticsPeriod.quarter.startOn(_now), DateTime(2026, 9));
    });

    test('twelve months rolls back across the year', () {
      expect(AnalyticsPeriod.year.startOn(_now), DateTime(2025, 12));
    });

    test('everything has no start at all', () {
      expect(AnalyticsPeriod.all.startOn(_now), isNull);
    });
  });

  test('an empty ledger is empty rather than zero-shaped', () {
    final r = AnalyticsResult.compute(const [], filter: const AnalyticsFilter(), now: _now);
    expect(r.isEmpty, isTrue);
    expect(r.byCategory, isEmpty);
    expect(r.percentOf(rupees(10)), 0);
  });

  test('only the top merchants come back, but the total still counts them all', () {
    final rows = [
      for (var i = 0; i < 20; i++) _t(i, rs: 100 + i, at: DateTime(2026, 11, 20), payee: 'Shop $i'),
    ];
    final r = AnalyticsResult.compute(rows, filter: const AnalyticsFilter(), now: _now, topMerchants: 5);
    expect(r.byMerchant.length, 5);
    expect(r.count, 20);
    expect(r.byMerchant.first.key, 'Shop 19', reason: 'biggest first');
  });
}
