import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/db/database.dart';
import '../sms/sms_parser.dart';
import 'categories.dart';
import 'money.dart';

/// On-device learning from the user's corrections. Three small learners:
///
/// * **Format memory**: a sender's message format (its opening words, numbers
///   masked) remembered as "a payment" or "not a payment", plus where the
///   amount and payee sit in it.
/// * **Merchant memory**: payee → the category the user chose.
/// * **Naive Bayes**: word statistics of everything the user has labelled,
///   to judge formats it hasn't seen once it has enough examples.
///
/// Nothing here leaves the phone.

/// "JK-PNBSMS-S" → "PNBSMS": the operator prefix and route suffix vary per message.
String senderCore(String sender) {
  final parts = sender.toUpperCase().split('-');
  if (parts.length >= 2 && parts.first.length == 2) parts.removeAt(0);
  if (parts.length >= 2 && parts.last.length == 1) parts.removeLast();
  return parts.join('-');
}

List<String> _words(String body) => body
    .toLowerCase()
    .replaceAll(RegExp(r'[a-z0-9._-]+@[a-z]+'), ' @vpa ')
    .replaceAll(RegExp(r'[x*]*\d[\d,.:/-]*'), ' # ')
    .split(RegExp(r'[^a-z#@]+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// A message's format: sender plus its opening words with numbers masked, up
/// to the word that introduces the other party ("to", "at", "by"…), where
/// the fixed text ends and the payee begins. At most eight words.
String formatKey(String sender, String body) {
  const lead = {'to', 'at', 'by', 'from', 'towards', 'for'};
  final key = <String>[];
  for (final w in _words(body)) {
    key.add(w);
    if (key.length == 8 || (lead.contains(w) && key.length > 1)) break;
  }
  return '${senderCore(sender)}|${key.join(' ')}';
}

/// A key narrow enough to name ONE message, used only for "this is not a
/// payment".
///
/// [formatKey] is deliberately broad so that teaching one message's shape
/// teaches the next one of the same shape. That is right for learning how to
/// *read* a format and wrong for learning to *ignore* one: an HDFC UPI debit
/// keys as `sent rs # from`, so a single skip taught on one of them buried
/// every HDFC payment the user ever made. A skip therefore keys on far more
/// of the message, including the words around the payee, so it suppresses
/// the message it was taught on and its near twins, not a whole bank.
String skipKey(String sender, String body) =>
    '${senderCore(sender)}#${_words(body).take(16).join(' ')}';

/// Features for the classifier: words and adjacent word pairs.
List<String> features(String sender, String body) {
  final w = _words(body);
  return [
    's:${senderCore(sender)}',
    ...w,
    for (var i = 0; i + 1 < w.length; i++) '${w[i]}_${w[i + 1]}',
  ];
}

/// Multinomial Naive Bayes with Laplace smoothing, two labels.
class NaiveBayes {
  NaiveBayes();
  final Map<bool, Map<String, int>> _counts = {true: {}, false: {}};
  final Map<bool, int> _docs = {true: 0, false: 0};
  final Map<bool, int> _totals = {true: 0, false: 0};

  int get examples => _docs[true]! + _docs[false]!;
  int examplesOf(bool label) => _docs[label]!;

  void learn(List<String> feats, bool isPayment) {
    _docs[isPayment] = _docs[isPayment]! + 1;
    for (final f in feats) {
      _counts[isPayment]![f] = (_counts[isPayment]![f] ?? 0) + 1;
      _totals[isPayment] = _totals[isPayment]! + 1;
    }
  }

  /// P(payment | features), or null until both labels have a few examples.
  double? paymentProbability(List<String> feats, {int minPerLabel = 3}) {
    if (_docs[true]! < minPerLabel || _docs[false]! < minPerLabel) return null;
    final vocab = {..._counts[true]!.keys, ..._counts[false]!.keys}.length + 1;
    double logp(bool l) {
      var lp = math.log(_docs[l]! / examples);
      for (final f in feats) {
        lp += math.log(((_counts[l]![f] ?? 0) + 1) / (_totals[l]! + vocab));
      }
      return lp;
    }

    final a = logp(true), b = logp(false);
    final m = math.max(a, b);
    return math.exp(a - m) / (math.exp(a - m) + math.exp(b - m));
  }

  String toJson() => jsonEncode({
        'd': {'1': _docs[true], '0': _docs[false]},
        't': {'1': _totals[true], '0': _totals[false]},
        'c': {'1': _counts[true], '0': _counts[false]},
      });

  static NaiveBayes fromJson(String? s) {
    final nb = NaiveBayes();
    if (s == null || s.isEmpty) return nb;
    final m = jsonDecode(s) as Map<String, dynamic>;
    for (final (k, label) in [('1', true), ('0', false)]) {
      nb._docs[label] = (m['d'] as Map)[k] as int;
      nb._totals[label] = (m['t'] as Map)[k] as int;
      nb._counts[label] = Map<String, int>.from((m['c'] as Map)[k] as Map);
    }
    return nb;
  }
}

/// Where a value sits in a format: the words just before it (and, for a
/// payee, the word that ends it).
@immutable
class ValueRule {
  const ValueRule({required this.amountAfter, this.payeeAfter, this.payeeBefore});

  /// The word right before the amount ("inr", "rs", "debited").
  final String amountAfter;
  final String? payeeAfter; // up to two words before the payee, e.g. "to"
  final String? payeeBefore; // the word right after it, e.g. "thru"

  Map<String, String?> toMap() => {'a': amountAfter, 'pa': payeeAfter, 'pb': payeeBefore};
  static ValueRule? fromMap(Map<String, dynamic>? m) =>
      m == null ? null : ValueRule(amountAfter: m['a'] as String, payeeAfter: m['pa'] as String?, payeeBefore: m['pb'] as String?);

  /// Learns from one message where the user said what the amount and payee are.
  static ValueRule? learn(String body, Paise amount, String? payee) {
    final amountRe = RegExp(r'([a-zA-Z]+)[.:\s]*\s*(?:₹\s*)?([0-9][0-9,]*(?:\.[0-9]{1,2})?)');
    String? before;
    for (final m in amountRe.allMatches(body)) {
      final v = double.tryParse(m.group(2)!.replaceAll(',', ''));
      if (v != null && rupees(v) == amount) {
        before = m.group(1)!.toLowerCase();
        break;
      }
    }
    if (before == null) return null;
    String? pa, pb;
    if (payee != null && payee.trim().length >= 2) {
      final i = body.toLowerCase().indexOf(payee.trim().toLowerCase());
      if (i >= 0) {
        final left = RegExp(r'([A-Za-z/]+)\s*$').firstMatch(body.substring(0, i))?.group(1);
        final right = RegExp(r'^\s*([A-Za-z]+|[.,;])').firstMatch(body.substring(i + payee.trim().length))?.group(1);
        pa = left?.toLowerCase();
        pb = right?.toLowerCase();
      }
    }
    return ValueRule(amountAfter: before, payeeAfter: pa, payeeBefore: pb);
  }

  Paise? amountIn(String body) {
    final m = RegExp('${RegExp.escape(amountAfter)}[.:\\s]*\\s*(?:₹\\s*)?([0-9][0-9,]*(?:\\.[0-9]{1,2})?)', caseSensitive: false).firstMatch(body);
    final v = m == null ? null : double.tryParse(m.group(1)!.replaceAll(',', ''));
    return v == null ? null : rupees(v);
  }

  String? payeeIn(String body) {
    if (payeeAfter == null) return null;
    final end = payeeBefore == null ? r'(?=[.,;\n]|$)' : (RegExp(r'^[.,;]$').hasMatch(payeeBefore!) ? '(?=${RegExp.escape(payeeBefore!)})' : '(?=\\s+${RegExp.escape(payeeBefore!)}\\b)');
    final m = RegExp('\\b${RegExp.escape(payeeAfter!)}\\s+(.{2,40}?)$end', caseSensitive: false).firstMatch(body);
    return m?.group(1)?.trim();
  }
}

/// What the user taught about one message format.
@immutable
class LearnedFormat {
  const LearnedFormat({required this.isPayment, this.direction, this.rule, this.examples = 1});
  final bool isPayment;
  final TxnDirection? direction;
  final ValueRule? rule;
  final int examples;

  Map<String, dynamic> toMap() => {'p': isPayment, 'd': direction?.name, 'r': rule?.toMap(), 'n': examples};
  static LearnedFormat fromMap(Map<String, dynamic> m) => LearnedFormat(
        isPayment: m['p'] as bool,
        direction: m['d'] == null ? null : TxnDirection.values.byName(m['d'] as String),
        rule: ValueRule.fromMap((m['r'] as Map?)?.cast<String, dynamic>()),
        examples: m['n'] as int? ?? 1,
      );
}

sealed class Verdict {
  const Verdict();
}

/// The user said messages like this aren't payments, or the classifier is sure.
class NotAPayment extends Verdict {
  const NotAPayment({required this.byClassifier});
  final bool byClassifier;
}

/// A format the user taught as a payment, read with the learned rule.
class ReadWithLearning extends Verdict {
  const ReadWithLearning(this.parsed);
  final ParsedSms parsed;
}

/// Nothing learned applies: use the built-in rules.
class UseRules extends Verdict {
  const UseRules();
}

/// Everything learned, as one snapshot the SMS pipeline can consult.
class SmsLearner {
  SmsLearner({Map<String, LearnedFormat>? formats, Map<String, String>? merchants, NaiveBayes? nb})
      : formats = formats ?? {},
        merchants = merchants ?? {},
        nb = nb ?? NaiveBayes();

  final Map<String, LearnedFormat> formats;
  /// payeeKey → category id. An id, not a [SpendCategory], because the
  /// user can file a merchant under a category they made themselves.
  final Map<String, String> merchants;
  final NaiveBayes nb;

  static String merchantKey(String payee) => payee.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  /// How sure the classifier must be before overriding the built-in rules.
  static const confident = 0.97;

  Verdict decide(String sender, String body, {required ParsedSms? byRules}) {
    // A skip taught on this exact message always holds: it is the user
    // saying the rules were wrong about this one.
    final narrow = formats[skipKey(sender, body)];
    if (narrow != null && !narrow.isPayment) return const NotAPayment(byClassifier: false);

    final f = formats[formatKey(sender, body)];
    // A skip taught on the shape generalises, which is what makes one
    // "not a payment" cover a sender's whole run of offers. It is honoured
    // only where the rules found no payment, though: an HDFC UPI debit keys
    // as `sent rs # from`, so honouring it blindly buried every HDFC payment
    // the user had, which is exactly what it used to do.
    if (f != null && !f.isPayment && byRules == null) return const NotAPayment(byClassifier: false);
    if (f != null && f.isPayment && f.rule != null) {
      final amount = f.rule!.amountIn(body);
      if (amount != null && amount > 0) {
        final payee = f.rule!.payeeIn(body) ?? byRules?.payee ?? 'Payment';
        return ReadWithLearning(ParsedSms(
          amount: amount,
          direction: f.direction ?? byRules?.direction ?? TxnDirection.debit,
          payee: payee,
          category: byRules?.category ?? SpendCategory.other,
          learnedCategoryId: categoryFor(payee) ?? byRules?.learnedCategoryId,
          bank: byRules?.bank ?? SmsParser.bankFrom(sender, body),
          accountMask: byRules?.accountMask,
          counterpartyMask: byRules?.counterpartyMask,
          vpa: byRules?.vpa,
          refNo: byRules?.refNo,
          cardBillPayment: byRules?.cardBillPayment ?? false,
          ownAccountHint: byRules?.ownAccountHint ?? false,
        ));
      }
    }
    // Unfamiliar format: only a confident classifier may drop what the rules found.
    if (byRules != null) {
      final p = nb.paymentProbability(features(sender, body));
      if (p != null && p < 1 - confident) return const NotAPayment(byClassifier: true);
    }
    return const UseRules();
  }

  String? categoryFor(String payee) => merchants[merchantKey(payee)];
}
