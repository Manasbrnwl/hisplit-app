import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/reminder_message.dart';

void main() {
  final d = DateTime(2026, 10, 1);
  LedgerLine l(int day, String title, int delta) => (at: d.add(Duration(days: day)), title: title, delta: delta);

  group('openItems', () {
    test('drops everything up to the last time the balance was settled', () {
      final lines = [l(0, 'Old dinner', 50000), l(1, 'Paid back', -50000), l(2, 'Rose Dining', 60000), l(3, 'Paid back', -20000)];
      final open = openItems(lines);
      expect(open.map((x) => x.title), ['Rose Dining', 'Paid back']);
      expect(open.fold<int>(0, (s, x) => s + x.delta), 40000);
    });

    test('accepts newest-first input', () {
      final open = openItems([l(3, 'Cab', 30000), l(2, 'Lunch', 20000)]);
      expect(open.map((x) => x.title), ['Lunch', 'Cab']);
    });

    test('a bill they paid can zero the balance mid-way', () {
      final open = openItems([l(0, 'Dinner', 30000), l(1, 'Cab they paid', -30000), l(2, 'Movie', 45000)]);
      expect(open.map((x) => x.title), ['Movie']);
    });
  });

  test('UPI link carries payee, amount and note, encoded', () {
    final link = upiPayLink(vpa: 'mansi@okhdfc', payeeName: 'Mansi B', amount: 40000, note: 'Hisplit: Rose Dining');
    expect(link, 'upi://pay?pa=mansi%40okhdfc&pn=Mansi%20B&am=400.00&cu=INR&tn=Hisplit%3A%20Rose%20Dining');
  });

  group('composeReminder', () {
    test('single bill subject, itemised text with pay details', () {
      final m = composeReminder(
        note: 'Hi Aarav, <b>nudge</b>',
        amount: 40000,
        items: [l(2, 'Rose Dining', 60000), l(3, 'You paid back', -20000)],
        senderName: 'Mansi',
        payLink: 'upi://pay?pa=x',
        senderVpa: 'mansi@okhdfc',
      );
      expect(m.subject, 'Quick reminder: ₹400 from our shared bills');
      expect(m.text, contains('• Rose Dining (3 Oct): ₹600'));
      expect(m.text, contains('• You paid back (4 Oct): −₹200'));
      expect(m.text, contains('Total: ₹400'));
      expect(m.text, contains('Pay to UPI ID: mansi@okhdfc'));
      expect(m.html, contains('&lt;b&gt;nudge&lt;/b&gt;'));
      expect(m.html, isNot(contains('<b>nudge')));
      expect(m.html, contains('Pay ₹400 with UPI'));
    });

    test('no UPI ID means no pay button', () {
      final m = composeReminder(note: 'Hi', amount: 60000, items: [l(2, 'Rose Dining', 60000)]);
      expect(m.subject, 'Quick reminder: ₹600 for Rose Dining');
      expect(m.html, isNot(contains('upi://')));
      expect(m.text, endsWith('Sent with Hisplit'));
    });
  });

  test('MIME encodes non-ASCII subject and body as base64 UTF-8', () {
    final raw = buildMime(to: 'a@b.com', subject: 'Quick reminder: ₹400', text: '₹400', html: '<p>₹400</p>', fromName: 'Mänsi', fromEmail: 'm@gmail.com');
    expect(raw, contains('To: a@b.com\r\n'));
    expect(raw, contains('Subject: =?UTF-8?B?${base64.encode(utf8.encode('Quick reminder: ₹400'))}?='));
    expect(raw, contains('From: =?UTF-8?B?'));
    expect(raw, contains(base64.encode(utf8.encode('₹400'))));
    expect(raw.split('\r\n').every((line) => line.length <= 998), isTrue);
  });

  test('email check', () {
    expect(looksLikeEmail('aarav@gmail.com'), isTrue);
    expect(looksLikeEmail(' aarav@gmail.com '), isTrue);
    expect(looksLikeEmail('aarav@gmail'), isFalse);
    expect(looksLikeEmail('aarav gmail.com'), isFalse);
  });
}
