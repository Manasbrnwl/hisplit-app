import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/balances.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/repayment_match.dart';
import 'package:hisplit/core/split_math.dart';
import 'package:hisplit/data/db/database.dart';

void main() {
  group('splitBill', () {
    const four = [SplitInput(personId: null), SplitInput(personId: 1), SplitInput(personId: 2), SplitInput(personId: 3)];

    test('equal split of ₹2,400 four ways', () {
      final r = splitBill(total: rupees(2400), method: SplitMethod.equal, people: four);
      expect(r.isValid, isTrue);
      expect(r.shares.values.toSet(), {rupees(600)});
      expect(r.mine, rupees(600));
      expect(r.others, rupees(1800));
    });

    test('₹100 three ways still adds up to exactly ₹100', () {
      final r = splitBill(total: rupees(100), method: SplitMethod.equal, people: four.take(3).toList());
      expect(r.shares.values.fold(0, (a, b) => a + b), rupees(100));
      expect(r.shares[null], 3334); // the leftover paisa goes to the first person
      expect(r.shares[1], 3333);
    });

    test('shares: 2 for the couple, 1 each for the rest', () {
      final r = splitBill(total: rupees(2000), method: SplitMethod.shares, people: const [
        SplitInput(personId: null, value: 2),
        SplitInput(personId: 1, value: 1),
        SplitInput(personId: 2, value: 1),
      ]);
      expect(r.shares, {null: rupees(1000), 1: rupees(500), 2: rupees(500)});
    });

    test('percent must total 100%', () {
      final bad = splitBill(total: rupees(1000), method: SplitMethod.percent, people: const [
        SplitInput(personId: null, value: 5000),
        SplitInput(personId: 1, value: 3000),
      ]);
      expect(bad.isValid, isFalse);
      expect(bad.error, '20% left to assign');

      final ok = splitBill(total: rupees(1000), method: SplitMethod.percent, people: const [
        SplitInput(personId: null, value: 5000),
        SplitInput(personId: 1, value: 5000),
      ]);
      expect(ok.shares, {null: rupees(500), 1: rupees(500)});
    });

    test('exact amounts must add up to the bill', () {
      final bad = splitBill(total: rupees(1000), method: SplitMethod.amounts, people: [
        SplitInput(personId: null, value: rupees(700)),
        SplitInput(personId: 1, value: rupees(200)),
      ]);
      expect(bad.error, '₹100 left to assign');
    });
  });

  group('computeBalances', () {
    test('I paid: everyone else owes me their share', () {
      final b = computeBalances([
        SplitFact(payerPersonId: null, myShare: rupees(600), othersShares: {1: rupees(600), 2: rupees(600)}),
      ], const []);
      expect(b, {1: rupees(600), 2: rupees(600)});
    });

    test('a friend paid: I owe them my share; the others are not my business', () {
      final b = computeBalances([
        SplitFact(payerPersonId: 1, myShare: rupees(320), othersShares: {2: rupees(320)}),
      ], const []);
      expect(b, {1: -rupees(320)});
    });

    test('repayments and my payments settle balances', () {
      final b = computeBalances([
        SplitFact(payerPersonId: null, myShare: rupees(600), othersShares: {1: rupees(600)}),
        SplitFact(payerPersonId: 2, myShare: rupees(450), othersShares: const {}),
      ], [
        SettlementFact(personId: 1, amount: rupees(600)), // they paid me
        SettlementFact(personId: 2, amount: -rupees(450)), // I paid them
      ]);
      expect(b, {1: 0, 2: 0});
    });
  });

  group('matchRepayment', () {
    const people = [
      PersonRef(id: 1, name: 'Nisha Kapoor'),
      PersonRef(id: 2, name: 'Aarav Mehta', upiId: 'aarav@okhdfc'),
      PersonRef(id: 3, name: 'Kabir'),
    ];
    final owes = {1: rupees(600), 2: rupees(920), 3: rupees(600)};

    test('by UPI ID', () {
      expect(matchRepayment(payerName: 'A MEHTA', payerVpa: 'aarav@okhdfc', amount: rupees(920), people: people, balances: owes), 2);
    });

    test('by name, either way round', () {
      expect(matchRepayment(payerName: 'Nisha', payerVpa: null, amount: rupees(600), people: people, balances: owes), 1);
      expect(matchRepayment(payerName: 'Kabir Joshi', payerVpa: 'kj@okaxis', amount: rupees(300), people: people, balances: owes), 3);
    });

    test('not when they owe nothing or less than the amount', () {
      expect(matchRepayment(payerName: 'Nisha Kapoor', payerVpa: null, amount: rupees(5000), people: people, balances: owes), isNull);
      expect(matchRepayment(payerName: 'Nisha Kapoor', payerVpa: null, amount: rupees(100), people: people, balances: {1: 0}), isNull);
    });

    test('not when the name is ambiguous', () {
      const twins = [PersonRef(id: 1, name: 'Nisha Kapoor'), PersonRef(id: 4, name: 'Nisha Rao')];
      expect(matchRepayment(payerName: 'Nisha', payerVpa: null, amount: rupees(100), people: twins, balances: {1: rupees(600), 4: rupees(600)}), isNull);
    });
  });
}
