import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/data/db/database.dart';
import 'package:hisplit/sms/self_transfer.dart';
import 'package:hisplit/sms/sms_parser.dart';

// Message shapes modelled on real Indian bank alerts. Names, numbers and
// references are made up.
void main() {
  group('debits', () {
    test('HDFC UPI multi-line', () {
      final p = SmsParser.parse('VM-HDFCBK',
          'Sent Rs.2400.00\nFrom HDFC Bank A/C *4821\nTo ROSE DINING\nOn 24/10/26\nRef 429812345678\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808')!;
      expect(p.direction, TxnDirection.debit);
      expect(p.amount, rupees(2400));
      expect(p.payee, 'Rose Dining');
      expect(p.accountMask, '4821');
      expect(p.bank, 'HDFC');
      expect(p.refNo, '429812345678');
      expect(p.category, SpendCategory.food);
    });

    test('HDFC card spend', () {
      final p = SmsParser.parse('AD-HDFCBK',
          'Spent Rs.318 On HDFC Bank Card 4821 At SWIGGY On 2026-10-24:13:40:12.Not You? To Block+Reissue Call 18002323232/SMS BLOCK CC 4821 to 7308080808')!;
      expect(p.direction, TxnDirection.debit);
      expect(p.amount, rupees(318));
      expect(p.payee, 'Swiggy');
      expect(p.accountMask, '4821');
      expect(p.category, SpendCategory.food);
    });

    test('ICICI debit names the payee before "credited"', () {
      final p = SmsParser.parse('JD-ICICIB',
          'ICICI Bank Acct XX123 debited for Rs 40.00 on 24-Oct-26; CHAI POINT credited. UPI:429812345679. Call 18002662 for dispute. SMS BLOCK 123 to 9215676766.')!;
      expect(p.direction, TxnDirection.debit);
      expect(p.amount, rupees(40));
      expect(p.payee, 'Chai Point');
      expect(p.accountMask, '123');
      expect(p.refNo, '429812345679');
    });

    test('SBI "debited by" without a currency symbol', () {
      final p = SmsParser.parse('VK-SBIUPI',
          'Dear UPI user A/C X5678 debited by 40.0 on date 24Oct26 trf to DELHI METRO Refno 429812345680. If not u? call 1800111109. -SBI')!;
      expect(p.direction, TxnDirection.debit);
      expect(p.amount, rupees(40));
      expect(p.payee, 'Delhi Metro');
      expect(p.category, SpendCategory.travel);
      expect(p.bank, 'SBI');
    });

    test('ignores the available balance amount', () {
      final p = SmsParser.parse('AX-AXISBK',
          'Avl Bal INR 52,000.00. INR 742.00 debited from A/c no. XX9012 on 23-10-26 at BLINKIT. -Axis Bank')!;
      expect(p.amount, rupees(742));
      expect(p.category, SpendCategory.groceries);
    });

    test('restaurant chains are food, and acronyms keep their capitals', () {
      final bbq = SmsParser.parse('VM-HDFCBK', 'Sent Rs.1200.00\nFrom HDFC Bank A/C *4821\nTo BARBEQUE NATION\nOn 24/10/26\nRef 429812347777')!;
      expect(bbq.payee, 'Barbeque Nation');
      expect(bbq.category, SpendCategory.food);

      final pvr = SmsParser.parse('VM-HDFCBK', 'Sent Rs.1800.00\nFrom HDFC Bank A/C *4821\nTo PVR CINEMAS\nOn 24/10/26\nRef 429812348888')!;
      expect(pvr.payee, 'PVR Cinemas');
      expect(pvr.category, SpendCategory.entertainment);
    });

    test('paying a person over UPI is categorised as People', () {
      final p = SmsParser.parse('VM-HDFCBK', 'Sent Rs.450.00\nFrom HDFC Bank A/C *4821\nTo dev.rao@okicici\nOn 22/10/26\nRef 429812340001')!;
      expect(p.payee, 'Dev Rao');
      expect(p.vpa, 'dev.rao@okicici');
      expect(p.category, SpendCategory.people);
    });
  });

  group('credits', () {
    test('Axis UPI credit with sender name after the ref', () {
      final p = SmsParser.parse('AX-AXISBK',
          'INR 450.00 credited to A/c no. XX9012 on 24-10-26 at 18:30:10 IST by UPI/429812345681/NISHA KAPOOR. Avl Bal INR 12,345.67 - Axis Bank')!;
      expect(p.direction, TxnDirection.credit);
      expect(p.amount, rupees(450));
      expect(p.payee, 'Nisha Kapoor');
      expect(p.accountMask, '9012');
    });

    test('Kotak received from a UPI ID', () {
      final p = SmsParser.parse('BZ-KOTAKB', 'Received Rs.450.00 in your Kotak Bank A/c X3456 from nisha.kapoor@okaxis on 24-10-26.UPI Ref:429812345682.')!;
      expect(p.direction, TxnDirection.credit);
      expect(p.payee, 'Nisha Kapoor');
      expect(p.accountMask, '3456');
      expect(p.refNo, '429812345682');
    });

    test('Indian digit grouping in amounts', () {
      final p = SmsParser.parse('AD-HDFCBK', 'Rs.1,20,000.00 credited to HDFC Bank A/c XX4821 on 01-10-26 by NEFT from ACME TECH PVT LTD. Avl bal: Rs.1,45,210.00')!;
      expect(p.amount, rupees(120000));
      expect(p.direction, TxnDirection.credit);
    });
  });

  group('not counted twice', () {
    test('credit card bill payment received on the card', () {
      final p = SmsParser.parse('AD-HDFCBK', 'Payment of Rs 14,210.00 has been received towards your HDFC Bank Credit Card ending 4821. Thank you.')!;
      expect(p.cardBillPayment, isTrue);
      expect(p.payee, 'Credit card bill');
    });

    test('paying the card bill through CRED from the bank account', () {
      final p = SmsParser.parse('VK-SBIUPI', 'Dear UPI user A/C X5678 debited by 14210.0 on date 22Oct26 trf to CRED Club Refno 429812340002. -SBI')!;
      expect(p.cardBillPayment, isTrue);
    });

    test('explicit transfer to own account', () {
      final p = SmsParser.parse('AD-HDFCBK', 'Rs.20000.00 transferred from A/c ...4821 to your own A/c ...3456 on 23-10-26. -HDFC Bank')!;
      expect(p.direction, TxnDirection.debit);
      expect(p.counterpartyMask, '3456');
      expect(p.ownAccountHint, isTrue);
    });
  });

  group('ignored', () {
    final ignored = {
      'OTP': ('AD-HDFCBK', '123456 is your OTP for txn of Rs 2,400.00 at ROSE DINING on HDFC Bank card 4821. Valid for 5 mins. Do not share.'),
      'personal text': ('+919812345678', 'Sent you Rs 500 for dinner, check'),
      'loan offer': ('AD-HDFCBK', 'Congratulations! You are eligible for a pre-approved loan of Rs 5,00,000. Apply now: hdfc.bank/pl'),
      'collect request': ('VM-PAYTM', 'Aarav Mehta has requested Rs 600 from you on Paytm UPI. Pay now.'),
      'upcoming autopay': ('AD-ICICIB', 'Rs 649 will be debited from your account on 28-Oct-26 for NETFLIX autopay.'),
      'failed payment': ('VM-HDFCBK', 'Your UPI payment of Rs 300 to ZOMATO has failed. Amount if debited will be refunded.'),
      'balance only': ('AD-SBIINB', 'Your A/c X5678 balance is Rs 23,456.10 as on 24-10-26.'),
    };
    ignored.forEach((name, msg) {
      test(name, () => expect(SmsParser.parse(msg.$1, msg.$2), isNull));
    });
  });

  group('findSelfTransfers', () {
    final t0 = DateTime(2026, 10, 23, 10);

    test('pairs a debit and a same-amount credit into another own account', () {
      final ids = findSelfTransfers([
        TransferCandidate(id: 1, amount: rupees(20000), direction: TxnDirection.debit, at: t0, accountMask: '4821'),
        TransferCandidate(id: 2, amount: rupees(20000), direction: TxnDirection.credit, at: t0.add(const Duration(minutes: 2)), accountMask: '3456'),
      ]);
      expect(ids, {1, 2});
    });

    test('a friend repaying into the same account you then spend from is not a transfer', () {
      final ids = findSelfTransfers([
        TransferCandidate(id: 1, amount: rupees(450), direction: TxnDirection.credit, at: t0, accountMask: '4821'),
        TransferCandidate(id: 2, amount: rupees(450), direction: TxnDirection.debit, at: t0.add(const Duration(minutes: 3)), accountMask: '4821'),
      ]);
      expect(ids, isEmpty);
    });

    test('debit to a destination account the user owns', () {
      final ids = findSelfTransfers([
        TransferCandidate(id: 1, amount: rupees(5000), direction: TxnDirection.debit, at: t0, accountMask: '4821', counterpartyMask: '3456'),
        TransferCandidate(id: 2, amount: rupees(10), direction: TxnDirection.debit, at: t0, accountMask: '3456'),
      ]);
      expect(ids, {1});
    });

    test('too far apart in time is not paired', () {
      final ids = findSelfTransfers([
        TransferCandidate(id: 1, amount: rupees(1000), direction: TxnDirection.debit, at: t0, accountMask: '4821'),
        TransferCandidate(id: 2, amount: rupees(1000), direction: TxnDirection.credit, at: t0.add(const Duration(hours: 2)), accountMask: '3456'),
      ]);
      expect(ids, isEmpty);
    });
  });
}
