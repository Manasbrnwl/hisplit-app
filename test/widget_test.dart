import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/today.dart';
import 'package:hisplit/data/db/database.dart';

Txn _txn(int id, int rupeesAmount, {
  TxnDirection direction = TxnDirection.debit,
  SpendCategory category = SpendCategory.food,
  TxnExclusion exclusion = TxnExclusion.none,
  SplitState splitState = SplitState.none,
}) =>
    Txn(
      id: id,
      amountPaise: rupees(rupeesAmount),
      direction: direction,
      payee: 'Payee $id',
      category: category.name,
      source: TxnSource.sms,
      exclusion: exclusion,
      occurredAt: DateTime(2026, 10, 24, 12, id),
      splitState: splitState,
      categoryByUser: false,
    );

void main() {
  group('formatInr', () {
    test('uses Indian digit grouping', () {
      expect(formatInr(rupees(120000)), '₹1,20,000');
      expect(formatInr(rupees(2400)), '₹2,400');
    });

    test('signs amounts when asked', () {
      expect(formatInr(-rupees(318), signed: true), '−₹318');
      expect(formatInr(rupees(450), signed: true), '+₹450');
    });
  });

  group('TodaySummary', () {
    test('counts only counted debits towards today', () {
      final s = TodaySummary.compute(budget: rupees(1200), today: [
        _txn(1, 2400),
        _txn(2, 318),
        _txn(3, 450, direction: TxnDirection.credit),
        _txn(4, 14210, direction: TxnDirection.credit, exclusion: TxnExclusion.cardBillPayment),
        _txn(5, 20000, exclusion: TxnExclusion.selfTransfer),
      ]);
      expect(s.spent, rupees(2718));
      expect(s.overBudget, isTrue);
      expect(s.left, -rupees(1518));
    });

    test('suggests the largest shareable bill above ₹800', () {
      final s = TodaySummary.compute(budget: rupees(1200), today: [
        _txn(1, 900, category: SpendCategory.travel),
        _txn(2, 2400),
        _txn(3, 3000, category: SpendCategory.shopping), // shopping is rarely shared
        _txn(4, 500),
      ]);
      expect(s.splitSuggestion?.id, 2);
    });

    test('a bill the user chose to split wins over a bigger suggestion', () {
      final s = TodaySummary.compute(budget: rupees(1200), today: [
        _txn(1, 2400),
        _txn(2, 300, category: SpendCategory.groceries, splitState: SplitState.pending),
      ]);
      expect(s.splitSuggestion?.id, 2);
    });

    test('"keep as mine" stops the suggestion', () {
      final s = TodaySummary.compute(budget: rupees(1200), today: [_txn(1, 2400, splitState: SplitState.dismissed)]);
      expect(s.splitSuggestion, isNull);
    });
  });
}
