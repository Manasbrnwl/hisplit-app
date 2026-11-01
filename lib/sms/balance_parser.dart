import '../core/money.dart';

/// Reads the account balance a bank SMS reports alongside the payment
/// ("... Avl Bal Rs.12,345.00").
///
/// [SmsParser] deliberately *skips* these numbers so a balance is never
/// mistaken for the transaction amount. This is the mirror of that guard: it
/// reads exactly the numbers the parser throws away, which is what lets the
/// forecast start from a real balance instead of a guess. Because every row
/// keeps its `rawSms`, the whole history can be backfilled in one pass.
abstract final class BalanceParser {
  static const _ci = false; // RegExp caseSensitive flag, for readability

  /// "Avl Bal", "Available Balance", "A/c Bal", "Closing Bal", "Bal:".
  ///
  /// A credit card's "Avl Limit" is money you may borrow, not money you have,
  /// so `limit` is not a balance word and never matches here.
  static final _label = RegExp(
    r'\b(?:(?:avl|aval|available|a\/c|ac|acct|account|closing|updated|net|total)\.?\s*)?bal(?:ance)?\b',
    caseSensitive: _ci,
  );

  /// What may sit between the label and the figure: ":", "-", "is", "of".
  static final _gap = RegExp(r'^[\s:：\-=]*(?:is|of|now)?[\s:\-]*(?:rs\.?|inr|₹)?\s*', caseSensitive: _ci);
  static final _figure = RegExp(r'^([0-9][0-9,]*(?:\.[0-9]{1,2})?)');

  /// A balance the message states outright, or null when it states none.
  ///
  /// Returns the first balance in the message: when a bank reports more than
  /// one ("Avl Bal … Total Bal …"), the available figure comes first and is
  /// the one worth planning against.
  static Paise? read(String text) {
    for (final m in _label.allMatches(text)) {
      final after = text.substring(m.end, (m.end + 28).clamp(0, text.length));
      final gap = _gap.firstMatch(after);
      if (gap == null) continue;
      final figure = _figure.firstMatch(after.substring(gap.end));
      if (figure == null) continue;
      final value = double.tryParse(figure.group(1)!.replaceAll(',', ''));
      if (value != null) return rupees(value);
    }
    return null;
  }
}
