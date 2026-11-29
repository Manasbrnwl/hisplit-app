import '../data/db/database.dart';

/// How the money actually left the account.
///
/// Nothing stores this: the ledger keeps what the bank wrote, and the bank
/// wrote a sentence. So it is read back out of that sentence, the same way
/// the amount and the payee were. Reading rather than storing also means a
/// better rule here improves every row already in the ledger, with no
/// migration and no re-import.
enum PayType {
  upi('UPI', 'Paid by UPI'),
  card('Card', 'Paid by card'),
  bank('Bank', 'Straight from the account'),
  cash('Cash', 'Added by you'),
  unknown('Unknown', 'The message did not say');

  const PayType(this.label, this.detail);

  final String label;
  final String detail;
}

/// Anything with a card number in it: "Card XX8361", "SBI Credit Card ending
/// 7042", "your debit card". Checked first, because a RuPay credit card used
/// through UPI says both words and the card is the instrument the money came
/// from — and the bill that follows.
final _card = RegExp(
  r'\b(?:credit|debit)\s*card\b|\bcard\s*(?:no\.?\s*)?(?:x+|\*+|ending\s+)\d|\bcard\s+x+\d',
  caseSensitive: false,
);

/// UPI by name, by VPA, or by the reference line every UPI alert carries.
final _upi = RegExp(r'\bupi\b|\bvpa\b|@[a-z]{2,}|\bupi\s*(?:ref|rrn)\b', caseSensitive: false);

/// What instrument this payment used.
PayType payTypeOf(Txn t) {
  if (t.source == TxnSource.manual) return PayType.cash;
  final body = t.rawSms;
  if (body == null || body.isEmpty) {
    // Nothing to read. A UPI id on the row is still real evidence.
    return t.vpa != null ? PayType.upi : (t.bank != null ? PayType.bank : PayType.unknown);
  }
  if (_card.hasMatch(body)) return PayType.card;
  if (t.vpa != null || _upi.hasMatch(body)) return PayType.upi;
  return t.bank != null ? PayType.bank : PayType.unknown;
}
