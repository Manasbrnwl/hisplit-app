import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/sms_learning.dart';
import 'package:hisplit/sms/sms_parser.dart';

// The shape of a payment reported missing from a production ledger. Details are made up.
const _sender = 'VM-HDFCBK';
const _body = 'Sent Rs.10.00\n'
    'From HDFC Bank A/C *6420\n'
    'To ROHAN MALHOTRA SO SURESHK\n'
    'On 24/11/26\n'
    'Ref 429812349999\n'
    'Not You?\n'
    'Call 18002586161/SMS BLOCK UPI to 7308080808';

// Another HDFC payment in the same shape, different amount and payee.
const _other = 'Sent Rs.2400.00\n'
    'From HDFC Bank A/C *4821\n'
    'To ROSE DINING\n'
    'On 24/10/26\n'
    'Ref 429812345678';

void main() {
  group('a learned skip must not silence a whole bank', () {
    test('the same shape shares a format key, but not a skip key', () {
      // Sharing a format key is the point: learning to read one HDFC UPI
      // debit teaches the next. Sharing a SKIP key is the bug, because one
      // "not a payment" then buries every payment of that shape.
      expect(formatKey(_sender, _body), formatKey(_sender, _other));
      expect(
        skipKey(_sender, _body),
        isNot(skipKey(_sender, _other)),
        reason: 'a skip must name one message, not a whole bank',
      );
    });

    test('a skip taught under the old broad key no longer buries payments', () {
      final learner = SmsLearner();
      // How an affected device looks today: the skip sits under the broad key.
      learner.formats[formatKey(_sender, _other)] = const LearnedFormat(isPayment: false);
      expect(
        learner.decide(_sender, _body, byRules: SmsParser.parse(_sender, _body)),
        isNot(isA<NotAPayment>()),
        reason: 'the upgrade has to give those payments back',
      );
    });

    test('a skip taught on one message leaves the next one readable', () {
      final learner = SmsLearner();
      // The user marks one message as not a payment, the new way.
      learner.formats[skipKey(_sender, _other)] = const LearnedFormat(isPayment: false);

      final rules = SmsParser.parse(_sender, _body);
      expect(rules, isNotNull, reason: 'the rules read this message perfectly');

      expect(
        learner.decide(_sender, _body, byRules: rules),
        isNot(isA<NotAPayment>()),
        reason: 'a different payment must survive someone else\'s skip',
      );
    });
  });

  group('the classifier may not overrule the rules', () {
    test('a lopsided history does not veto a payment the rules read', () {
      final learner = SmsLearner();
      // A plausible history: lots of junk taught as skip, a few payments.
      for (var i = 0; i < 23; i++) {
        learner.nb.learn(features('AX-AXISBK', 'Your OTP is $i. Do not share it with anyone.'), false);
      }
      for (var i = 0; i < 3; i++) {
        learner.nb.learn(features('VM-HDFCBK', 'Sent Rs.$i.00 From HDFC Bank A/C *4821 To SHOP $i On 01/01/26'), true);
      }

      final rules = SmsParser.parse(_sender, _body);
      expect(rules, isNotNull);

      final verdict = learner.decide(_sender, _body, byRules: rules);
      expect(
        verdict,
        isNot(isA<NotAPayment>()),
        reason: 'the rules found an amount, an account and a bank: the '
            'classifier is there to catch what the rules miss, not to '
            'throw away what they got right',
      );
    });

    test('the message it was actually taught on is still skipped', () {
      final learner = SmsLearner();
      learner.formats[skipKey(_sender, _other)] = const LearnedFormat(isPayment: false);
      expect(
        learner.decide(_sender, _other, byRules: SmsParser.parse(_sender, _other)),
        isA<NotAPayment>(),
        reason: 'teaching a skip still has to work',
      );
    });

    test('the classifier still skips what the rules could not read', () {
      final learner = SmsLearner();
      for (var i = 0; i < 4; i++) {
        learner.nb.learn(features('AX-AXISBK', 'Your OTP is $i. Do not share it.'), false);
        learner.nb.learn(features('VM-HDFCBK', 'Sent Rs.$i.00 From HDFC Bank A/C *4821 To SHOP $i On 01/01/26'), true);
      }
      // Nothing for the rules to go on: the learner is free to judge.
      expect(learner.decide('AX-AXISBK', 'Your OTP is 998877. Do not share it.', byRules: null), isA<Verdict>());
    });
  });
}
