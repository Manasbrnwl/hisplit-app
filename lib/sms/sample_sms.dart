import 'sms_channel.dart';

/// Realistic but fictional bank alerts for debug builds and emulators, dated
/// relative to [now] so they always land in the current month.
List<RawSms> sampleSms(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime at(int daysAgo, int hour, [int minute = 0]) {
    final d = today.subtract(Duration(days: daysAgo)).add(Duration(hours: hour, minutes: minute));
    // Keep samples inside the current month so the month view shows them.
    return d.month == now.month ? d : DateTime(now.year, now.month, 1, hour, minute);
  }

  return [
    RawSms(sender: 'AD-ICICIB', at: at(0, 9, 5), body: 'ICICI Bank Acct XX123 debited for Rs 40.00 on today; CHAI POINT credited. UPI:429812345679.'),
    RawSms(sender: 'AD-HDFCBK', at: at(0, 13, 40), body: 'Spent Rs.318 On HDFC Bank Card 4821 At SWIGGY On today.Not You? Call 18002323232'),
    RawSms(sender: 'VK-SBIUPI', at: at(0, 18, 30), body: 'Dear UPI user A/C X5678 debited by 40.0 on date today trf to DELHI METRO Refno 429812345680. -SBI'),
    RawSms(sender: 'BZ-KOTAKB', at: at(0, 19, 2), body: 'Received Rs.450.00 in your Kotak Bank A/c X3456 from nisha.kapoor@okaxis.UPI Ref:429812345682.'),
    RawSms(sender: 'VM-HDFCBK', at: at(0, 21, 12), body: 'Sent Rs.2400.00\nFrom HDFC Bank A/C *4821\nTo ROSE DINING\nOn today\nRef 429812345678\nNot You?'),
    RawSms(sender: 'AX-AXISBK', at: at(1, 11, 15), body: 'INR 742.00 debited from A/c no. XX9012 at BLINKIT. Avl Bal INR 52,000.00 -Axis Bank'),
    RawSms(sender: 'VM-HDFCBK', at: at(1, 6, 50), body: 'Sent Rs.1280.00\nFrom HDFC Bank A/C *4821\nTo UBER INDIA\nRef 429812340010'),
    RawSms(sender: 'AD-HDFCBK', at: at(1, 10, 0), body: 'Rs.20000.00 transferred from A/c ...4821 to A/c ...3456 on yesterday. -HDFC Bank'),
    RawSms(sender: 'BZ-KOTAKB', at: at(1, 10, 1), body: 'Received Rs.20000.00 in your Kotak Bank A/c X3456 from HDFC A/c 4821. Ref:429812340011.'),
    RawSms(sender: 'AD-HDFCBK', at: at(2, 9, 30), body: 'Payment of Rs 14,210.00 has been received towards your HDFC Bank Credit Card ending 4821. Thank you.'),
    RawSms(sender: 'VK-SBIUPI', at: at(2, 9, 29), body: 'Dear UPI user A/C X5678 debited by 14210.0 trf to CRED Club Refno 429812340002. -SBI'),
    RawSms(sender: 'AD-ICICIB', at: at(3, 20, 10), body: 'ICICI Bank Acct XX123 debited for Rs 649.00; NETFLIX credited. UPI:429812340012.'),
    RawSms(sender: 'VM-HDFCBK', at: at(4, 12, 0), body: 'Sent Rs.450.00\nFrom HDFC Bank A/C *4821\nTo dev.rao@okicici\nRef 429812340001'),
    RawSms(sender: 'AD-HDFCBK', at: at(5, 17, 45), body: 'Spent Rs.2199 On HDFC Bank Card 4821 At AMAZON On 2026.Not You? Call 18002323232'),
    RawSms(sender: 'AD-HDFCBK', at: at(6, 9, 0), body: '123456 is your OTP for txn of Rs 999.00 at MYNTRA. Do not share.'),
  ];
}
