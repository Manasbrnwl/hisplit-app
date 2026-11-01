import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/sms/balance_parser.dart';
import 'package:hisplit/sms/sms_parser.dart';

// Message shapes modelled on real Indian bank alerts. Names, numbers and
// references are made up.
void main() {
  group('reads the balance the bank states', () {
    test('Axis "Avl Bal INR"', () {
      expect(
        BalanceParser.read('INR 742.00 debited from A/c no. XX9012 at BLINKIT. Avl Bal INR 52,000.00 -Axis Bank'),
        rupees(52000),
      );
    });

    test('Federal "Bal Rs" with no label prefix', () {
      expect(
        BalanceParser.read(
            'Debited Rs 1.00 from a/c **1234 on 24Oct26 21:38 via UPI to 1234sharmaji. Ref 661234567816.Bal Rs 6558.95. Not you?Call 18004251199 -Federal Bank'),
        rupees(6558.95),
      );
    });

    test('PNB "AvlBal" run together, figure followed by a bracket', () {
      expect(
        BalanceParser.read('A/c XX1234 credited for INR 200.00 on 24-10-26 11:45:57 by ROHIT SHARMA thru UPI.AvlBal INR 17710.35(UPI:331234567802).-PNB'),
        rupees(17710.35),
      );
    });

    test('PNB "Aval Bal" with no currency word', () {
      expect(
        BalanceParser.read(
            'Ac XX6150 Credited with Rs.5047.69,22-10-2026 09:01:18 thru NEFT from HDFCH0123456751/TMF REDEMPTION POOL A. Aval Bal 17510.35 CR Helpline 18001800/18002021-PNB'),
        rupees(17510.35),
      );
    });

    test('HDFC "Avl bal:" with a colon and lakh grouping', () {
      expect(
        BalanceParser.read('Rs.1,20,000.00 credited to HDFC Bank A/c XX4821 on 01-10-26 by NEFT from ACME TECH PVT LTD. Avl bal: Rs.1,45,210.00'),
        rupees(145210),
      );
    });

    test('SBI "balance is Rs"', () {
      expect(BalanceParser.read('Your A/c X5678 balance is Rs 23,456.10 as on 24-10-26.'), rupees(23456.10));
    });
  });

  group('refuses what is not a balance', () {
    test('a credit card available limit is borrowable money, not yours', () {
      expect(
        BalanceParser.read(
            'INR 83.00 spent on IndusInd Card XX8361 on 24-10-2026 07:44:53 pm at UPI CHAISTAN. Avl Lmt: INR 173,314.60. To dispute, call 18602677777/SMS BLOCK 8361 to 5676757'),
        isNull,
      );
    });

    test('a message with no balance at all', () {
      expect(
        BalanceParser.read('Sent Rs.2400.00 From HDFC Bank A/C *4821 To ROSE DINING On 24/10/26 Ref 429812345678'),
        isNull,
      );
    });

    test('the word balance with no figure after it', () {
      expect(BalanceParser.read('Balance enquiry is now available on the app. -Axis Bank'), isNull);
    });
  });

  group('agrees with the transaction parser', () {
    // The parser skips the balance; this reads it. On the same message the two
    // must never return the same number, or one of them has taken the other's.
    const axis = 'Avl Bal INR 52,000.00. INR 742.00 debited from A/c no. XX9012 on 23-10-26 at BLINKIT. -Axis Bank';

    test('amount and balance are read separately from one message', () {
      expect(SmsParser.parse('AX-AXISBK', axis)!.amount, rupees(742));
      expect(BalanceParser.read(axis), rupees(52000));
    });

    test('a card spend has an amount but no balance', () {
      const card =
          'INR 60.00 spent on IndusInd Card XX8361 on 24-10-2026 12:06:00 am at UPI M22OZ8ROE35OU. Avl Lmt: INR 173,397.60. To dispute, call 18602677777/SMS BLOCK 8361 to 5676757';
      expect(SmsParser.parse('JK-INDUSB-S', card)!.amount, rupees(60));
      expect(BalanceParser.read(card), isNull);
    });
  });
}
