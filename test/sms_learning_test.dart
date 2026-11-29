import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/sms_learning.dart';
import 'package:hisplit/data/db/database.dart';
import 'package:hisplit/sms/sms_parser.dart';

void main() {
  test('sender core and format key ignore the route prefix and numbers', () {
    expect(senderCore('JK-PNBSMS-S'), 'PNBSMS');
    expect(senderCore('VM-HDFCBK'), 'HDFCBK');
    final a = formatKey('JK-PNBSMS-S', 'A/c X6150 debited INR 24990.00 Dt 18-10-26 11:47:26 to LUXEM HOSPITALI thru UPI');
    final b = formatKey('JD-PNBSMS-S', 'A/c X6150 debited INR 569.05 Dt 14-10-26 00:49:12 to Premium Bikes z thru UPI');
    expect(a, b);
  });

  test('learns where the amount and payee are from one example', () {
    const body = 'Spent Rs.1,240.50 at BLUE TOKAI COFFEE on your MyCard 4821 on 23-10-26. Avl bal Rs.5000';
    final rule = ValueRule.learn(body, rupees(1240.50), 'BLUE TOKAI COFFEE')!;
    expect(rule.amountAfter, 'rs');
    expect(rule.payeeAfter, 'at');
    expect(rule.payeeBefore, 'on');
    // A new message in the same format, different values.
    const next = 'Spent Rs.89.00 at THIRD WAVE on your MyCard 4821 on 24-10-26. Avl bal Rs.4911';
    expect(rule.amountIn(next), rupees(89));
    expect(rule.payeeIn(next), 'THIRD WAVE');
  });

  test('a format taught as "not a payment" is skipped; taught as payment is read', () {
    const ad = 'Unlock up to Rs 1,00,000 Snapmint credit benefits, once all your EMIs are paid https://x';
    const card = 'Spent Rs.1,240.50 at BLUE TOKAI on your MyCard 4821 on 23-10-26.';
    final learner = SmsLearner(formats: {
      formatKey('VM-SNPMNT-P', ad): const LearnedFormat(isPayment: false),
      formatKey('AX-MYBANK-S', card): LearnedFormat(isPayment: true, direction: TxnDirection.debit, rule: ValueRule.learn(card, rupees(1240.50), 'BLUE TOKAI')),
    }, merchants: {'third wave': 'food'});

    expect(learner.decide('AD-SNPMNT-P', 'Unlock up to Rs 50,000 Snapmint credit benefits, once all your EMIs are paid', byRules: null), isA<NotAPayment>());
    final v = learner.decide('JM-MYBANK-S', 'Spent Rs.89.00 at THIRD WAVE on your MyCard 4821 on 24-10-26.', byRules: null);
    expect(v, isA<ReadWithLearning>());
    final p = (v as ReadWithLearning).parsed;
    expect(p.amount, rupees(89));
    expect(p.payee, 'THIRD WAVE');
    // Merchant memory now carries an id, so it can point at a category the
    // user made themselves; the rules' own guess stays beside it untouched.
    expect(p.categoryId, 'food');
    expect(p.learnedCategoryId, 'food');
    expect(learner.decide('JM-OTHER-S', 'Debited Rs 5 from a/c', byRules: null), isA<UseRules>());
  });

  test('naive bayes needs examples of both kinds, then separates them', () {
    final nb = NaiveBayes();
    expect(nb.paymentProbability(features('X-BANK', 'debited rs 5')), isNull);
    for (final s in ['Debited Rs 200 from a/c X1 via UPI to shop', 'Debited Rs 90 from a/c X1 via UPI to cafe', 'Debited Rs 15 from a/c X1 via UPI to auto']) {
      nb.learn(features('AX-FEDBNK-T', s), true);
    }
    for (final s in ['Get Rs 500 cashback on your next recharge, offer ends today', 'Win Rs 1000 vouchers, offer valid till Sunday', 'Exclusive offer: Rs 200 off on shoes']) {
      nb.learn(features('VM-PROMO-P', s), false);
    }
    final pay = nb.paymentProbability(features('JM-FEDBNK-T', 'Debited Rs 47 from a/c X1 via UPI to bakery'))!;
    final promo = nb.paymentProbability(features('VM-PROMO-P', 'Grab Rs 300 off, offer ends tonight'))!;
    expect(pay, greaterThan(.9));
    expect(promo, lessThan(.1));
    final round = NaiveBayes.fromJson(nb.toJson());
    expect(round.paymentProbability(features('VM-PROMO-P', 'Grab Rs 300 off, offer ends tonight')), closeTo(promo, 1e-9));
  });

  test('a confident classifier can drop what the rules picked up; an unsure one cannot', () {
    final nb = NaiveBayes();
    for (var i = 0; i < 6; i++) {
      nb.learn(features('VM-PROMO-P', 'Exclusive offer Rs ${i}00 off paid members only'), false);
      nb.learn(features('AX-FEDBNK-T', 'Debited Rs $i from a/c X1 via UPI to shop'), true);
    }
    final learner = SmsLearner(nb: nb);
    const rules = ParsedSms(amount: 100, direction: TxnDirection.debit, payee: 'X', category: SpendCategory.other);
    expect(learner.decide('VM-PROMO-P', 'Exclusive offer Rs 700 off paid members only', byRules: rules), isA<NotAPayment>());
    expect(learner.decide('AX-FEDBNK-T', 'Debited Rs 9 from a/c X1 via UPI to shop', byRules: rules), isA<UseRules>());
  });
}
