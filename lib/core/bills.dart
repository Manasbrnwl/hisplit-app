import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData, Icons;

import '../sms/sms_parser.dart';
import 'money.dart';

enum BillKind {
  card('Credit card', Icons.credit_card_rounded),
  insurance('Insurance', Icons.health_and_safety_outlined),
  sip('Investment', Icons.trending_up_rounded),
  emi('EMI', Icons.event_repeat_rounded),
  autopay('Autopay', Icons.autorenew_rounded),
  other('Bill', Icons.receipt_long_outlined);

  const BillKind(this.label, this.icon);
  final String label;
  final IconData icon;

  static BillKind fromId(String id) => BillKind.values.firstWhere((k) => k.name == id, orElse: () => BillKind.other);
}

@immutable
class ParsedBill {
  const ParsedBill({required this.kind, required this.title, required this.amount, required this.due, this.minDue, this.ref});
  final BillKind kind;
  final String title;
  final Paise amount;
  final DateTime due; // midnight
  final Paise? minDue;
  final String? ref; // last digits of the card or policy

  /// Two SMS about the same bill share this, whatever each calls it: the
  /// insurer's "premium due" and the bank's "autopay on Policybazaar".
  String get key => '$amount|${due.year}-${due.month}-${due.day}';

  /// When two SMS describe one bill, keep the more telling description.
  static int specificity(BillKind k) => switch (k) {
        BillKind.card || BillKind.insurance || BillKind.sip || BillKind.emi => 2,
        BillKind.autopay => 1,
        BillKind.other => 0,
      };
}

/// Reads payment *reminders* (card statements, premiums due, autopay and
/// EMI notices), which the transaction parser deliberately ignores.
class BillParser {
  static const _ci = false;
  static const _amt = r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)';
  static const _months = 'jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec';

  static final _promo = RegExp(r'pre-?approved|\boffer\b|apply now|\bunlock\b|\bdeals?\b|discount|balance transfer|cashback|\bwin\b', caseSensitive: _ci);
  static final _done = RegExp(r'has been (?:executed|processed|paid|received|debited)|successfully (?:executed|debited|paid|created|cancelled)|\bis successful\b|\bcredited\b|\bdeclined\b', caseSensitive: _ci);

  // Card statements
  static final _cardTotal = RegExp('total (?:amt|amount) due.{0,60}?$_amt', caseSensitive: _ci);
  static final _cardShort = RegExp('$_amt\\s+due on your (.{2,40}?credit card)', caseSensitive: _ci);
  static final _cardMin = RegExp('min(?:imum)?\\.?\\s*(?:amt\\.?|amount)?\\s*due[^0-9]{0,30}?$_amt', caseSensitive: _ci);
  static final _cardMask = RegExp(r'card(?:\s*(?:ending|no\.?|number))?\s*[x*]*\s*(\d{2,4})\b', caseSensitive: _ci);

  // Premiums
  static final _premium = RegExp('premium of $_amt|payment of $_amt for your|$_amt\\s+for (?:your )?.{0,30}polic', caseSensitive: _ci);
  static final _policyRef = RegExp(r'polic(?:y|ies)\s*(?:no\.?|number)?\s*[:\-]?\s*([a-z0-9]*?(\d{2,4}))\b', caseSensitive: _ci);

  // Autopay / mandates that haven't run yet
  static final _autopay = RegExp('will be debited for $_amt on (\\S+) for (?:upi )?autopay on ([^,.]+)', caseSensitive: _ci);

  // EMIs: "Next EMI Rs 819.71 due 3 November"
  static final _emi = RegExp('(?:next )?emi (?:of )?$_amt\\s*(?:is )?due\\s*(?:on\\s*)?(\\d{1,2}(?:st|nd|rd|th)?\\s+(?:$_months)[a-z]*)', caseSensitive: _ci);

  static final _dueDate = RegExp(
    '(?:payable by|due by|due on(?: due date)?|due date|deducted on(?: due date)?|by)\\s*[:\\-]?\\s*'
    '(\\d{4}-\\d{2}-\\d{2}|\\d{1,2}[/-]\\d{1,2}[/-]\\d{2,4}|\\d{1,2}[\\s-](?:$_months)[a-z]*[\\s-]\\d{2,4}|\\d{1,2}(?:st|nd|rd|th)?\\s+(?:$_months)[a-z]*)',
    caseSensitive: _ci,
  );

  // A merchant or insurer confirming a payment ("…has been successfully debited",
  // "Thank you for the payment of INR 3295"): not ledger material, but it settles a bill.
  static final _confirmations = [
    RegExp('payment of $_amt.{0,90}?(?:has been )?successfully (?:debited|paid|received)', caseSensitive: _ci),
    RegExp('thank you for (?:the |your )?payment of $_amt', caseSensitive: _ci),
    RegExp('for $_amt\\s+successfully executed', caseSensitive: _ci),
    RegExp('(?:premium|payment|instal?lment) of $_amt (?:has been |was )?(?:received|paid|processed)', caseSensitive: _ci),
  ];

  /// The amount a payment confirmation says was paid, or null.
  static Paise? paidAmount(String body) {
    for (final r in _confirmations) {
      final m = r.firstMatch(body);
      if (m != null) return _paise(m.group(1));
    }
    return null;
  }

  static ParsedBill? parse(String sender, String body, {required DateTime received}) {
    final text = body.replaceAll('\r', ' ');
    if (_promo.hasMatch(text) || _done.hasMatch(text)) return null;

    // Autopay first: it names its own date and merchant.
    final ap = _autopay.firstMatch(text);
    if (ap != null) {
      final due = parseDate(ap.group(2)!, received);
      final amount = _paise(ap.group(1));
      if (due == null || amount == null || amount <= 0) return null;
      final merchant = ap.group(3)!.trim();
      final isSip = RegExp(r'indian clearing|iccl|\bbse\b|groww|zerodha|mutual|\bmf\b|\bsip\b', caseSensitive: false).hasMatch(merchant);
      return ParsedBill(
        kind: isSip ? BillKind.sip : BillKind.autopay,
        title: isSip ? 'Mutual fund SIP' : _tidy(merchant),
        amount: amount,
        due: due,
      );
    }

    final emi = _emi.firstMatch(text);
    if (emi != null) {
      final due = parseDate(emi.group(2)!, received);
      final amount = _paise(emi.group(1));
      if (due == null || amount == null || amount <= 0) return null;
      return ParsedBill(kind: BillKind.emi, title: '${_issuer(sender, text) ?? 'Loan'} EMI', amount: amount, due: due);
    }

    final dueText = _dueDate.firstMatch(text)?.group(1);
    final due = dueText == null ? null : parseDate(dueText, received);
    if (due == null) return null;

    // A card bill has a statement total; "debited from your credit card" in a premium notice doesn't make it one.
    final cardTotal = _paise(_cardTotal.firstMatch(text)?.group(1)) ?? _paise(_cardShort.firstMatch(text)?.group(1));
    if (cardTotal != null && RegExp(r'credit card', caseSensitive: false).hasMatch(text)) {
      final total = cardTotal;
      if (total <= 0) return null;
      final mask = _cardMask.allMatches(text).map((m) => m.group(1)!).where((d) => d.length >= 2).firstOrNull;
      final issuer = _issuer(sender, text);
      return ParsedBill(
        kind: BillKind.card,
        title: '${issuer ?? 'Credit'} card',
        amount: total,
        minDue: _paise(_cardMin.firstMatch(text)?.group(1)),
        due: due,
        ref: mask == null ? null : (mask.length > 4 ? mask.substring(mask.length - 4) : mask),
      );
    }

    final prem = _premium.firstMatch(text);
    if (prem != null && RegExp(r'premium|polic', caseSensitive: false).hasMatch(text)) {
      final amount = _paise(prem.group(1) ?? prem.group(2) ?? prem.group(3));
      if (amount == null || amount <= 0) return null;
      final ref = _policyRef.firstMatch(text)?.group(2);
      return ParsedBill(kind: BillKind.insurance, title: '${_insurer(sender, text)} premium', amount: amount, due: due, ref: ref);
    }
    return null;
  }

  /// "11/11/26", "28/10/2026", "18-Oct-26", "2026-10-18", "3 November" (year
  /// inferred: the next such date on or after a week before [received]).
  static DateTime? parseDate(String s, DateTime received) {
    final t = s.trim().toLowerCase();
    int year(String y) => y.length == 2 ? 2000 + int.parse(y) : int.parse(y);
    DateTime? valid(int y, int m, int d) {
      if (m < 1 || m > 12 || d < 1 || d > 31) return null;
      final dt = DateTime(y, m, d);
      return dt.month == m ? dt : null;
    }

    var m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(t);
    if (m != null) return valid(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
    m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})$').firstMatch(t);
    if (m != null) return valid(year(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
    m = RegExp('^(\\d{1,2})[\\s-]($_months)[a-z]*[\\s-](\\d{2,4})\$').firstMatch(t);
    if (m != null) return valid(year(m.group(3)!), _monthIndex(m.group(2)!), int.parse(m.group(1)!));
    m = RegExp('^(\\d{1,2})(?:st|nd|rd|th)?\\s+($_months)[a-z]*\$').firstMatch(t);
    if (m != null) {
      final day = int.parse(m.group(1)!), month = _monthIndex(m.group(2)!);
      final floor = DateTime(received.year, received.month, received.day).subtract(const Duration(days: 7));
      for (final y in [received.year, received.year + 1]) {
        final d = valid(y, month, day);
        if (d != null && !d.isBefore(floor)) return d;
      }
    }
    return null;
  }

  static int _monthIndex(String m) => _months.split('|').indexOf(m.substring(0, 3)) + 1;

  static Paise? _paise(String? s) {
    if (s == null) return null;
    final v = double.tryParse(s.replaceAll(',', ''));
    return v == null ? null : rupees(v);
  }

  static const _issuers = {
    'INDUS': 'IndusInd', 'SBICRD': 'SBI', 'MYSBIC': 'SBI', 'SBI': 'SBI', 'HDFC': 'HDFC', 'ICICI': 'ICICI', 'AXIS': 'Axis', 'KOTAK': 'Kotak',
    'IDFC': 'IDFC First', 'RBL': 'RBL', 'AMEX': 'Amex', 'JTEDGE': 'Jupiter Edge', 'ONECRD': 'OneCard', 'SNPMNT': 'Snapmint', 'BAJAJ': 'Bajaj Finance',
  };

  static String? _issuer(String sender, String text) {
    final s = sender.toUpperCase();
    for (final e in _issuers.entries) {
      if (s.contains(e.key)) return e.value;
    }
    return SmsParser.bankFrom(sender, text);
  }

  static const _insurers = {
    'HDFCLE': 'HDFC Life', 'HDFC LIFE': 'HDFC Life', 'ICICIP': 'ICICI Pru Life', 'IPRU': 'ICICI Pru Life', 'ICICI PRU': 'ICICI Pru Life',
    'CAREAD': 'Care Health', 'CARE HEALTH': 'Care Health', 'STARHL': 'Star Health', 'STAR HEALTH': 'Star Health', 'NIVABUPA': 'Niva Bupa',
    'MAXLIFE': 'Max Life', 'TATAAIA': 'Tata AIA', 'LICIND': 'LIC', ' LIC ': 'LIC', 'BAJAJALLIANZ': 'Bajaj Allianz', 'ACKO': 'Acko', 'DIGIT': 'Digit',
  };

  static String _insurer(String sender, String text) {
    // The policy's own insurer beats the broker who sent the message.
    final hay = ' ${text.toUpperCase()} ';
    for (final e in _insurers.entries) {
      if (e.key.length > 6 && hay.contains(e.key)) return e.value;
    }
    for (final e in _insurers.entries) {
      if (hay.contains(' ${e.key.trim()} ') || hay.contains(e.key)) return e.value;
    }
    final s = sender.toUpperCase();
    for (final e in _insurers.entries) {
      if (s.contains(e.key.trim())) return e.value;
    }
    return 'Insurance';
  }

  static String _tidy(String s) => s.trim().split(RegExp(r'\s+')).map((w) => w.length <= 3 && w == w.toUpperCase() ? w : w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
}

/// A bill is paid by a payment of about its amount (or, for a card, anything
/// from the minimum to the total that went to a card bill) between the
/// reminder and a week after the due date.
@immutable
class PaymentRef {
  const PaymentRef({required this.id, required this.amount, required this.at, required this.isCardBill, required this.isDebit});
  final int id;
  final Paise amount;
  final DateTime at;
  final bool isCardBill;
  final bool isDebit;
}

int? findPayment({
  required BillKind kind,
  required Paise amount,
  Paise? minDue,
  required DateTime due,
  required DateTime noticed,
  required List<PaymentRef> payments,
  Set<int> taken = const {},
}) {
  final from = noticed.subtract(const Duration(days: 1));
  final to = due.add(const Duration(days: 7));
  for (final p in payments) {
    if (taken.contains(p.id) || p.at.isBefore(from) || p.at.isAfter(to)) continue;
    if (kind == BillKind.card) {
      // The card bill shows as a bank debit to the issuer/CRED, or the issuer's "payment received".
      if (p.isCardBill && p.amount >= (minDue ?? amount) - 100 && p.amount <= amount + 100) return p.id;
    } else {
      if (p.isDebit && (p.amount - amount).abs() <= 100) return p.id;
    }
  }
  return null;
}
