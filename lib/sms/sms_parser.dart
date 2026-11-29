import 'package:flutter/foundation.dart';

import '../core/categories.dart';
import '../core/money.dart';
import '../data/db/database.dart';

/// A bank/UPI transaction read out of one SMS.
@immutable
class ParsedSms {
  const ParsedSms({
    required this.amount,
    required this.direction,
    required this.payee,
    required this.category,
    this.bank,
    this.accountMask,
    this.counterpartyMask,
    this.vpa,
    this.refNo,
    this.cardBillPayment = false,
    this.ownAccountHint = false,
    this.learnedCategoryId,
  });

  final Paise amount;
  final TxnDirection direction;
  final String payee;
  final SpendCategory category;
  final String? bank;
  final String? accountMask;
  final String? counterpartyMask;
  final String? vpa;
  final String? refNo;

  /// Paying a credit-card bill: the card spends were already counted.
  final bool cardBillPayment;

  /// The SMS itself says the money went to the user's own account.
  final bool ownAccountHint;

  /// What the user taught for this merchant, which may be a category they
  /// made themselves. The rules can only ever classify into [category],
  /// because the keyword lists are written against the nine built-in ids;
  /// learning is how a spend reaches "Rent" or "Scooter".
  final String? learnedCategoryId;

  /// The id actually stored on the transaction.
  String get categoryId => learnedCategoryId ?? category.name;

  @override
  String toString() => 'ParsedSms(${direction.name} $amount → $payee [${category.name}] a/c=$accountMask cp=$counterpartyMask '
      'bank=$bank ref=$refNo vpa=$vpa cardBill=$cardBillPayment own=$ownAccountHint)';
}

/// Reads Indian bank, card and UPI alert SMS. Pure Dart, so every format is
/// covered by unit tests. Returns null for anything that is not a completed
/// transaction: OTPs, offers, balance alerts, collect requests, personal texts.
abstract final class SmsParser {
  static const _ci = false; // RegExp caseSensitive flag, for readability

  static final _personalSender = RegExp(r'^\+?\d{6,}$');
  static final _otp = RegExp(r'\b(otp|one[- ]time password|verification code)\b', caseSensitive: _ci);
  static final _completedVerb = RegExp(r'\b(debited|credited|spent|sent rs|received rs)\b', caseSensitive: _ci);
  static final _promo = RegExp(r'pre-?approved|\boffer\b|apply now|\beligible\b|loan of|\bwin\b|limited period|click here|\bunlock\b|\bup to (?:rs|inr|₹)|\bdeals?\b', caseSensitive: _ci);
  static final _request = RegExp(r'has requested|collect request|requesting (?:rs|inr|₹)|is due on|due date|will be (?:debited|deducted)|\bpremium due\b|auto-?pay (?:is )?scheduled', caseSensitive: _ci);
  static final _notMoney = RegExp(r'\b(?:bonus|reward|loyalty)\s+points?\b|loyalty account', caseSensitive: _ci);
  static final _failed = RegExp(r'\b(failed|declined|unsuccessful|reversed)\b', caseSensitive: _ci);

  static final _amount = RegExp(r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)', caseSensitive: _ci);
  static final _amountBy = RegExp(r'(?:debited|credited)\s+by\s+(?:rs\.?|inr|₹)?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)', caseSensitive: _ci);
  static final _balanceContext = RegExp(r'(bal|balance|limit|avl|available)[^0-9]{0,12}$', caseSensitive: _ci);

  static final _debitVerb = RegExp(r'\b(debited|spent|sent|paid|withdrawn|purchase|debit|transferred from|used for|txn of)\b', caseSensitive: _ci);
  static final _creditVerb = RegExp(r'\b(credited|received|deposited|refund(?:ed)?|added)\b', caseSensitive: _ci);

  static final _accountMask = RegExp(
    r'(?:a\/c|\bac\b|acct|account|card)(?:\s*(?:no\.?|number))?(?:\s*ending(?:\s*with)?)?\s*[:\-]?\s*[x*.]*\s*(\d{3,6})\b',
    caseSensitive: _ci,
  );
  static final _counterpartyMask = RegExp(
    r'\bto\s+(?:your\s+)?(?:own\s+)?(?:a\/c|acct|account)\s*(?:no\.?)?\s*[x*.]*\s*(\d{3,6})\b',
    caseSensitive: _ci,
  );
  static final _ownAccount = RegExp(r'own (?:a\/c|acct|account)|self[- ]transfer|\bto self\b', caseSensitive: _ci);
  static final _ref = RegExp(r'(?:ref(?:erence)?(?:\s*no\.?)?|refno|rrn|upi(?:\s*ref)?(?:\s*no\.?)?)[\s:.#/\-]*(\d{8,14})', caseSensitive: _ci);
  static final _vpa = RegExp(r'\b([a-z0-9._-]{2,40}@[a-z]{2,20})\b', caseSensitive: _ci);

  // Payee patterns. Name characters exclude newlines so a field ends at a line break.
  static const _name = r"[a-z0-9][a-z0-9 &.'*_@\-]{1,40}?";
  static const _end = r'\s*(?=\bon\b|\bref|\brrn\b|\bupi\b|\bvia\b|\bthru\b|\bthrough\b|\bavl\b|\bif\b|\bnot\b|\.\s|\.$|\n|;|,|$)';
  // "To dispute, call…" / "to block" are instructions, not payees.
  static const _notAccount = r'(?!your\b|own\b|a\/c|acct|account|dispute\b|block\b|report\b|stop\b|unsubscribe\b|know\b|avoid\b|check\b)';
  static const _notBankAccount = r'(?!your\b|a\/c|acct|account|hdfc|icici|sbi|axis|kotak)';
  static final _toPayee = RegExp('\\b(?:trf\\s+)?to\\s+(?:vpa\\s+)?$_notAccount($_name)$_end', caseSensitive: _ci);
  static final _atPayee = RegExp('\\bat\\s+($_name)$_end', caseSensitive: _ci);
  static final _semicolonPayee = RegExp(';\\s*($_name)\\s+credited', caseSensitive: _ci);
  // NEFT: "from HDFCH0123456751/TMF REDEMPTION POOL A" names the sender after the slash.
  static final _fromSlashPayee = RegExp(r'\bfrom\s+[a-z0-9]{6,}\/([a-z][a-z0-9 &.]{2,40}?)(?=\.\s|\.$|\s+aval|\s+avl|\n|$)', caseSensitive: _ci);
  static final _fromPayee = RegExp('\\bfrom\\s+(?:vpa\\s+)?$_notBankAccount($_name)$_end', caseSensitive: _ci);
  static final _upiSlashPayee = RegExp(r'upi\/\d+\/([a-z][a-z .]{1,40}?)(?=\/|\.|\s{2}|$)', caseSensitive: _ci);
  static final _byPayee = RegExp(r'\bby\s+(?!upi\b|neft\b|imps\b)([a-z][a-z .]{1,40}?)' + _end, caseSensitive: _ci);

  static final _cardBillReceived = RegExp(
    r'(payment|amount) of (?:rs\.?|inr|₹)\s*[0-9,.]+ .{0,40}?(received|credited).{0,60}card|received towards your .{0,30}card|thank you for (?:the |your )?payment.{0,60}card',
    caseSensitive: _ci,
  );
  // A UPI payment *to* a bank is almost always its credit card (or loan) bill.
  static final _bankPayee = RegExp(r'\b(?:indusind|hdfc|icici|axis|kotak|idfc|rbl|yes|au|sbi|federal|bob|canara)\s+bank\b|\bsbi ?card\b|\bcard ?services?\b', caseSensitive: _ci);
  // Checked against the payee only: "spent on your SBI Credit Card at AMAZON" is a purchase.
  static final _cardBillPayee = RegExp(r'\bcred\b|cred club|credit ?card|\bcc (?:bill|payment)|billdesk.{0,10}(?:card|cc)', caseSensitive: _ci);
  // Money leaving a card is a purchase, even when the merchant is CRED.
  static final _cardSpend = RegExp(r'\bspent on (?:your )?.{0,25}\bcard\b|\bused for .{0,20}\bat\b', caseSensitive: _ci);
  // ...and these phrases anywhere mean the money went to a card bill.
  static final _cardBillText = RegExp(r'towards (?:your )?(?:[a-z]+ )?credit ?card|credit ?card (?:bill|dues|payment)|\bcc (?:bill|payment)|billdesk.{0,10}(?:card|cc)', caseSensitive: _ci);

  static ParsedSms? parse(String sender, String body) {
    final text = body.replaceAll('\r', '');
    if (_personalSender.hasMatch(sender.trim())) return null;
    if (_otp.hasMatch(text) && !_completedVerb.hasMatch(text)) return null;
    if (_request.hasMatch(text) || _failed.hasMatch(text) || _notMoney.hasMatch(text)) return null;

    final accountMask = _lastDigits(_accountMask.firstMatch(text)?.group(1));
    if (_promo.hasMatch(text) && accountMask == null) return null;

    // A merchant's own receipt ("Team Policybazaar"): the bank sends the real alert.
    if (accountMask == null && bankFrom(sender, text) == null) return null;

    final amount = _findAmount(text);
    if (amount == null || amount <= 0) return null;

    final direction = _direction(text);
    if (direction == null) return null;

    final rawPayee = _payee(text, direction);
    final cardBill = (direction == TxnDirection.credit && _cardBillReceived.hasMatch(text)) ||
        (direction == TxnDirection.debit &&
            !_cardSpend.hasMatch(text) &&
            (_cardBillText.hasMatch(text) || _cardBillPayee.hasMatch(rawPayee ?? '') || _bankPayee.hasMatch(rawPayee ?? '')));

    // "credited to A/c 9012" names the user's own account, not a destination.
    final counterparty =
        direction == TxnDirection.debit ? _lastDigits(_counterpartyMask.firstMatch(text)?.group(1)) : null;
    final vpa = _vpa.firstMatch(text)?.group(1)?.toLowerCase();
    final payee = cardBill
        ? 'Credit card bill'
        : counterparty != null
            ? 'Account ••$counterparty'
            : _prettyPayee(rawPayee ?? vpa) ?? (direction == TxnDirection.debit ? 'Payment' : 'Money received');

    return ParsedSms(
      amount: amount,
      direction: direction,
      payee: payee,
      category: cardBill || counterparty != null ? SpendCategory.other : categorise(payee, vpa: vpa),
      bank: bankFrom(sender, text),
      accountMask: accountMask,
      counterpartyMask: counterparty,
      vpa: vpa,
      refNo: _ref.firstMatch(text)?.group(1),
      cardBillPayment: cardBill,
      ownAccountHint: _ownAccount.hasMatch(text),
    );
  }

  static Paise? _findAmount(String text) {
    for (final m in [..._amountBy.allMatches(text), ..._amount.allMatches(text)]..sort((a, b) => a.start - b.start)) {
      final before = text.substring((m.start - 20).clamp(0, m.start), m.start);
      if (_balanceContext.hasMatch(before)) continue;
      final value = double.tryParse(m.group(1)!.replaceAll(',', ''));
      if (value != null) return rupees(value);
    }
    return null;
  }

  static TxnDirection? _direction(String text) {
    final d = _debitVerb.firstMatch(text)?.start;
    final c = _creditVerb.firstMatch(text)?.start;
    if (d == null && c == null) return null;
    if (c == null) return TxnDirection.debit;
    if (d == null) return TxnDirection.credit;
    return d < c ? TxnDirection.debit : TxnDirection.credit;
  }

  static String? _payee(String text, TxnDirection direction) {
    final patterns = direction == TxnDirection.debit
        ? [_toPayee, _atPayee, _semicolonPayee]
        : [_fromSlashPayee, _fromPayee, _upiSlashPayee, _byPayee, _semicolonPayee];
    for (final p in patterns) {
      final v = p.firstMatch(text)?.group(1)?.trim();
      if (v != null && v.isNotEmpty && !RegExp(r'^\d+$').hasMatch(v)) return v;
    }
    return null;
  }

  static String? _lastDigits(String? digits) =>
      digits == null ? null : (digits.length > 4 ? digits.substring(digits.length - 4) : digits);

  /// "ROSE DINING" → "Rose Dining"; "nisha.k@okaxis" → "Nisha K".
  static String? _prettyPayee(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.contains('@')) s = s.split('@').first.replaceAll(RegExp(r'[._\-\d]+'), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r"[.\-*']+$"), '').trim();
    // Card alerts say "at UPI CHAISTAN": the rail isn't part of the name.
    s = s.replaceFirst(RegExp(r'^upi\s+', caseSensitive: false), '');
    // "M22OZ8ROE35OU" is a merchant ID, not something a person would recognise.
    if (RegExp(r'^[a-z0-9]{8,}$', caseSensitive: false).hasMatch(s) && RegExp(r'\d.*\d').hasMatch(s) && RegExp('[a-z]', caseSensitive: false).hasMatch(s)) {
      final letters = s.replaceFirst(RegExp(r'^\d+'), '');
      // "1234sharmaji": a handle with a number in front still reads as a name.
      if (!RegExp(r'^[a-z]{4,}$', caseSensitive: false).hasMatch(letters)) return 'UPI payment';
      s = letters;
    } else {
      s = s.replaceFirst(RegExp(r'^\d{3,}(?=[a-z]{4,}$)', caseSensitive: false), '');
    }
    if (s.isEmpty) return null;
    final isShouting = s == s.toUpperCase() || s == s.toLowerCase();
    if (!isShouting) return s;
    return s.split(' ').map(_titleWord).join(' ');
  }

  static const _keepUpper = {'IRCTC', 'ATM', 'LIC', 'ACT', 'UPI', 'IKEA', 'CRED', 'AWS'};

  /// "ROSE" → "Rose", but acronyms stay: "PVR", "KFC", "HPCL", "IRCTC".
  static String _titleWord(String w) {
    if (w.isEmpty) return w;
    final upper = w.toUpperCase();
    if (_keepUpper.contains(upper) || (w.length <= 5 && !RegExp('[AEIOUY]').hasMatch(upper))) return upper;
    return upper[0] + w.substring(1).toLowerCase();
  }

  static const _banks = {
    'HDFC': 'HDFC', 'ICICI': 'ICICI', 'SBI': 'SBI', 'AXIS': 'Axis', 'KOTAK': 'Kotak', 'YESB': 'Yes Bank',
    'IDFC': 'IDFC First', 'PNB': 'PNB', 'BOB': 'Bank of Baroda', 'BARODA': 'Bank of Baroda', 'INDUS': 'IndusInd',
    'CANBNK': 'Canara', 'CANARA': 'Canara', 'UNION': 'Union Bank', 'FEDBNK': 'Federal', 'FEDERAL': 'Federal',
    'AUBANK': 'AU', 'PAYTM': 'Paytm', 'AIRTEL': 'Airtel', 'JUPITER': 'Jupiter', 'FIBANK': 'Fi', 'SLICE': 'slice',
  };

  static String? bankFrom(String sender, String body) {
    final s = sender.toUpperCase();
    for (final e in _banks.entries) {
      if (s.contains(e.key)) return e.value;
    }
    final b = body.toUpperCase();
    for (final e in _banks.entries) {
      if (b.contains('${e.key} BANK') || b.contains('-${e.key}')) return e.value;
    }
    return null;
  }

  static const _keywords = <SpendCategory, List<String>>{
    SpendCategory.food: ['swiggy', 'zomato', 'dining', 'restaurant', 'cafe', 'chai', 'starbucks', 'dominos', 'pizza', 'mcdonald', 'kfc', 'burger', 'bakery', 'eatclub', 'haldiram', 'biryani', 'dhaba', 'barbeque', 'bbq', 'grill', 'kitchen', 'bistro', 'brewery', 'pub ', 'social', 'chaayos'],
    SpendCategory.groceries: ['blinkit', 'zepto', 'bigbasket', 'instamart', 'dmart', 'grofers', 'jiomart', 'more retail', 'kirana', 'supermarket'],
    SpendCategory.shopping: ['amazon', 'flipkart', 'myntra', 'ajio', 'nykaa', 'meesho', 'tata cliq', 'decathlon', 'ikea', 'croma', 'reliance digital'],
    SpendCategory.travel: ['metro', 'uber', 'ola', 'rapido', 'irctc', 'indigo', 'air india', 'vistara', 'akasa', 'makemytrip', 'goibibo', 'redbus', 'fuel', 'petrol', 'hpcl', 'bpcl', 'indian oil', 'fastag', 'parking',
      // Pumps are usually named "<name> Filling Station", and SBI truncates
      // the payee at 20 characters ("RISHABHFILLINGSTATIO"), so match the
      // stem rather than the whole word.
      'fillingstatio', 'filling station', 'petrol pump', 'petroleum', 'hotel', 'hospitali', 'resort', 'oyo', 'airbnb', 'treebo', 'fabhotel'],
    SpendCategory.bills: ['electricity', 'bescom', 'tata power', 'adani', 'jio', 'airtel', 'vodafone', 'vi ', 'bsnl', 'recharge', 'broadband', 'act fibernet', 'gas', 'water', 'insurance', 'lic', 'rent'],
    SpendCategory.entertainment: ['netflix', 'spotify', 'hotstar', 'prime video', 'bookmyshow', 'pvr', 'inox', 'youtube', 'steam', 'playstation'],
    SpendCategory.health: ['pharmacy', 'apollo', 'medplus', '1mg', 'pharmeasy', 'netmeds', 'hospital ', 'clinic', 'diagnostic', 'lab'],
  };

  /// The merchant keywords, for the native popup to resolve a default
  /// category with. Shared rather than copied into Kotlin: two keyword
  /// tables would drift apart within a release.
  static Map<String, List<String>> get keywords => {
        for (final e in _keywords.entries) e.key.name: e.value,
      };

  static SpendCategory categorise(String payee, {String? vpa}) {
    final p = ' ${payee.toLowerCase()} ';
    for (final e in _keywords.entries) {
      if (e.value.any(p.contains)) return e.key;
    }
    // A personal UPI handle (name@bank) with no merchant keyword is a person.
    if (vpa != null && !RegExp(r'^(?:paytmqr|q\d|bharatpe|razorpay|payu|pos)', caseSensitive: false).hasMatch(vpa)) {
      return SpendCategory.people;
    }
    return SpendCategory.other;
  }
}
