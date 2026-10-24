import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/bills.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/data/bills_repository.dart';
import 'package:hisplit/data/db/database.dart';

// Real reminder shapes from an Indian inbox (numbers changed).
void main() {
  final rx = DateTime(2026, 10, 24, 10);
  ParsedBill? p(String sender, String body, [DateTime? at]) => BillParser.parse(sender, body, received: at ?? rx);

  group('credit cards', () {
    test('IndusInd short due notice', () {
      final b = p('JK-INDUSB-S', 'INR 5502.00 due on your Indusind Bank Credit Card XX8361 by 11/11/26. Min. Due: INR 111.00. If dues unpaid or over limit, click here to pay online immediately: https://pay.billdesk.com/x')!;
      expect(b.kind, BillKind.card);
      expect(b.title, 'IndusInd card');
      expect(b.amount, rupees(5502));
      expect(b.minDue, rupees(111));
      expect(b.due, DateTime(2026, 11, 11));
      expect(b.ref, '8361');
    });

    test('IndusInd statement alert', () {
      final b = p('JD-INDUSB-S', '22/09/26 Stmt Alert: Total Amount Due on your IndusInd Bank Credit Card XXXX8361 is INR 783.00 and Minimum Amount Due is INR 100.00, payable by 12/10/26. Payment to be made immediately', DateTime(2026, 9, 22))!;
      expect(b.amount, rupees(783));
      expect(b.minDue, rupees(100));
      expect(b.due, DateTime(2026, 10, 12));
    });

    test('SBI e-statement', () {
      final b = p('JM-MYSBIC-S', 'E-statement of SBI Credit Card ending XX09 dated 07/09/2026 has been mailed. If not received, SMS ENRS to 5676791. Total Amt Due Rs 1170; Min Amt Due Rs 200; Payable by 27/09/2026. Click https://sbicard.com/q to pay your bill', DateTime(2026, 9, 7))!;
      expect(b.title, 'SBI card');
      expect(b.amount, rupees(1170));
      expect(b.minDue, rupees(200));
      expect(b.due, DateTime(2026, 9, 27));
      expect(b.ref, '09');
    });

    test('a zero bill is no bill', () {
      expect(p('AD-JTEDGE-S', 'Your Edge CSB Bank RuPay Credit Card bill for Rs.0.00 has been generated. Tap here to track your spends'), isNull);
    });
  });

  group('insurance', () {
    test('HDFC Life premium due', () {
      final b = p('VM-HDFCLE-S', 'Premium of INR 3295 for HDFC Life policy 12345678 is due on 28/10/2026. To pay & secure your financial goals, click https://1kx.in/x . Pls ignore if already paid-PY_HDFC Life')!;
      expect(b.kind, BillKind.insurance);
      expect(b.title, 'HDFC Life premium');
      expect(b.amount, rupees(3295));
      expect(b.due, DateTime(2026, 10, 28));
    });

    test('insurer and broker notices for one premium are the same bill', () {
      final insurer = p('AX-ICICIP-S', 'ICICIPru policy K1234567 is due. Premium of Rs. 5000 will be deducted on due date 18-Oct-26 as per standing instructions. You may choose to pay in advance now at https://s.ipru.co/x', DateTime(2026, 10, 10))!;
      final broker = p('TX-POLBAZ-S', 'Rohan payment of Rs.5000 for your iPru policy no. K1234567 is due on 2026-10-18. The amount will be debited from your credit card/bank account. Please maintain sufficient balance. Team Policybazaar', DateTime(2026, 10, 11))!;
      expect(insurer.title, 'ICICI Pru Life premium');
      expect(broker.title, 'ICICI Pru Life premium');
      expect(insurer.due, DateTime(2026, 10, 18));
      expect(insurer.key, broker.key);
    });
  });

  group('autopay, SIP, EMI', () {
    test('UPI autopay subscription', () {
      final b = p('JK-PNBSMS-S', 'A/c XX6150 will be debited for Rs.119.00 on 18-10-26 for UPI Autopay on Spotify India,UMN:d73e@okaxis.Maintain balance-PNB', DateTime(2026, 10, 16))!;
      expect(b.kind, BillKind.autopay);
      expect(b.title, 'Spotify India');
      expect(b.amount, rupees(119));
      expect(b.due, DateTime(2026, 10, 18));
    });

    test('autopay to the clearing corporation is a mutual fund SIP', () {
      final b = p('JK-PNBSMS-S', 'A/c XX6150 will be debited for Rs.1000.00 on 12-10-26 for UPI Autopay on Indian Clearing,UMN:95ab@yesg.Maintain balance-PNB', DateTime(2026, 10, 10))!;
      expect(b.kind, BillKind.sip);
      expect(b.title, 'Mutual fund SIP');
    });

    test('EMI with a day and month only', () {
      final b = p('CP-SNPMNT-S', 'Fuaark order done via Snapmint. Rs 820 paid now. Next EMI Rs 819.71 due 3 November. Track & pay on Snapmint App https://snpmt.in/x', DateTime(2026, 10, 5))!;
      expect(b.kind, BillKind.emi);
      expect(b.title, 'Snapmint EMI');
      expect(b.amount, rupees(819.71));
      expect(b.due, DateTime(2026, 11, 3));
    });
  });

  group('not bills', () {
    for (final (sender, body) in [
      ('VA-SBICRD-S', 'Dear Cardholder, with the Balance Transfer on EMI facility on your credit card, you can avoid high interest rates! Simply transfer'),
      ('VM-SNPMNT-P', 'Shop iPhones at Rs 5407 per mon on 0% EMI with Snapmint. No credit card needed: https://snpmt.in/x'),
      ('VK-FEDBNK-S', 'Dear Customer, Your mandate with ref no- 32ab registered against Policybazaar In for Rs 5000.00 successfully executed on 18-09-2026 07:42:51.'),
      ('JD-PNBSMS-S', 'Your UPI-Mandate is successfully created towards JIO PLATFORMS LIMITED for Rs.13428.00. Funds are blocked from A/C No. XX6150.'),
      ('JK-NIMFND-S', 'SIP txn under folio XXXXXXXX3907 has been processed. Click https://gi9.in/x for more details on txn. NIMF'),
      ('JM-BATAIn-S', 'Dear Bata Member, Thank you for being a valuable customer. Use 300 bonus points on Rs. 1000 bill till 20 Sep. at store. T&C'),
    ]) {
      test(sender, () => expect(p(sender, body), isNull));
    }
  });

  group('paid detection', () {
    final noticed = DateTime(2026, 10, 24);
    test('card bill paid with anything between minimum and total', () {
      final id = findPayment(
        kind: BillKind.card, amount: rupees(5502), minDue: rupees(111), due: DateTime(2026, 11, 11), noticed: noticed,
        payments: [
          PaymentRef(id: 1, amount: rupees(5502), at: DateTime(2026, 11, 2), isCardBill: false, isDebit: true), // a purchase
          PaymentRef(id: 2, amount: rupees(3000), at: DateTime(2026, 11, 5), isCardBill: true, isDebit: true),
        ],
      );
      expect(id, 2);
    });

    test('premium paid by a debit of the same amount around the due date', () {
      expect(
        findPayment(kind: BillKind.insurance, amount: rupees(5000), due: DateTime(2026, 10, 18), noticed: DateTime(2026, 10, 10), payments: [
          PaymentRef(id: 7, amount: rupees(5000), at: DateTime(2026, 10, 18, 7), isCardBill: false, isDebit: true),
        ]),
        7,
      );
    });

    test('a payment long after the due date does not count', () {
      expect(
        findPayment(kind: BillKind.autopay, amount: rupees(119), due: DateTime(2026, 10, 18), noticed: DateTime(2026, 10, 16), payments: [
          PaymentRef(id: 3, amount: rupees(119), at: DateTime(2026, 11, 20), isCardBill: false, isDebit: true),
        ]),
        isNull,
      );
    });
  });

  test('repeating bills: next month, end-of-month and next year', () {
    expect(nextDue(DateTime(2026, 10, 5), BillRepeat.monthly), DateTime(2026, 11, 5));
    expect(nextDue(DateTime(2026, 1, 31), BillRepeat.monthly), DateTime(2026, 2, 28));
    expect(nextDue(DateTime(2026, 12, 15), BillRepeat.monthly), DateTime(2027, 1, 15));
    expect(nextDue(DateTime(2028, 2, 29), BillRepeat.yearly), DateTime(2029, 2, 28));
    expect(nextDue(DateTime(2026, 10, 5), BillRepeat.none), isNull);
  });

  test('payment confirmations from insurers and brokers', () {
    expect(BillParser.paidAmount('Rohan payment of Rs.3295.00 for your HDFC Life policy no. 12345678 has been successfully debited on Sep 28, 2026. Team Policybazaar'), rupees(3295));
    expect(BillParser.paidAmount('Dear Customer, Thank you for the payment of INR 3295 towards policy no. 12345678. The payment receipt is subject to realisation of funds.'), rupees(3295));
    expect(BillParser.paidAmount('Your mandate with ref no- 32ab registered against Policybazaar In for Rs 5000.00 successfully executed on 18-09-2026'), rupees(5000));
    expect(BillParser.paidAmount('Premium of INR 3295 for HDFC Life policy 12345678 is due on 28/10/2026.'), isNull);
  });

  test('autopay and premium for the same amount and day are one bill', () {
    final autopay = BillParser.parse('JK-PNBSMS-S', 'A/c XX6150 will be debited for Rs.3295.00 on 28-09-26 for UPI Autopay on Policybazaar In,UMN:ab@okaxis.Maintain balance-PNB', received: DateTime(2026, 9, 26))!;
    final premium = BillParser.parse('VM-HDFCLE-S', 'Premium of INR 3295 for HDFC Life policy 12345678 is due on 28/09/2026.', received: DateTime(2026, 9, 20))!;
    expect(autopay.key, premium.key);
    expect(ParsedBill.specificity(premium.kind) > ParsedBill.specificity(autopay.kind), isTrue);
  });
}
