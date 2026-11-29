import 'package:flutter/foundation.dart';

import '../data/db/database.dart';
import 'categories.dart';
import 'money.dart';
import 'month.dart';

/// How close a category is to its limit. A third state between fine and over
/// exists on purpose: "four days of slack" is not an emergency, and rendering
/// it in alarm red is what teaches people to ignore the colour.
enum EnvelopeState { fine, tight, over }

/// One category's limit for one month, and what has gone against it.
@immutable
class Envelope {
  const Envelope({
    required this.category,
    required this.limit,
    required this.spent,
    required this.userSet,
    required this.estimated,
  });

  /// The category id, not a [SpendCategory]: a user's own category has
  /// an envelope like any other, and a renamed one keeps this id.
  final String category;
  final Paise limit;
  final Paise spent;

  /// The user has set this limit themselves; proposals must not overwrite it.
  final bool userSet;

  /// Proposed from less than [EnvelopePlan.confidentMonths] months of history,
  /// so the UI must say so rather than present a guess as a plan.
  final bool estimated;

  Paise get left => limit - spent;
  bool get over => spent > limit;

  /// 0..1, clamped: a bar never overflows its track.
  double get used => limit <= 0 ? (spent > 0 ? 1 : 0) : (spent / limit).clamp(0.0, 1.0);

  /// "Tight" starts at 80% — far enough from the limit that there is still
  /// something to do about it.
  static const tightAt = 0.8;

  EnvelopeState get state => over
      ? EnvelopeState.over
      : used >= tightAt
          ? EnvelopeState.tight
          : EnvelopeState.fine;

  /// What a day can cost for the rest of the month and still fit the limit.
  /// Null once nothing is left — there is no honest daily figure then.
  Paise? dailyPace(int daysLeft) => left <= 0 || daysLeft <= 0 ? null : floorToRupee(left ~/ daysLeft);
}

/// Every envelope for a month, plus the totals the plan screen needs.
@immutable
class EnvelopePlan {
  const EnvelopePlan({required this.month, required this.envelopes, required this.monthsOfHistory});

  final MonthKey month;
  final List<Envelope> envelopes; // biggest limit first
  final int monthsOfHistory;

  /// Below this, proposals are marked estimated: one or two months of a
  /// user's spending is not yet a habit.
  static const confidentMonths = 3;

  Paise get totalLimit => envelopes.fold(0, (a, e) => a + e.limit);
  Paise get totalSpent => envelopes.fold(0, (a, e) => a + e.spent);
  Paise get totalLeft => totalLimit - totalSpent;
  bool get anyOver => envelopes.any((e) => e.over);
  List<Envelope> get over => [for (final e in envelopes) if (e.over) e];

  /// Builds the month's envelopes from stored limits plus this month's spend.
  ///
  /// [stored] holds whatever the user has saved; any category missing from it
  /// gets a limit proposed from [history]. That is the point of the module:
  /// the plan is complete before the user touches a control.
  static EnvelopePlan build({
    required MonthKey month,
    required List<Txn> history,
    required Map<String, (Paise, bool)> stored, // category id -> (limit, userSet)
    required DateTime now,
  }) {
    final spent = spendByCategory(history, month);
    final proposals = proposeLimits(history, upTo: month);
    final months = monthsCovered(history, upTo: month);

    final categories = <String>{...stored.keys, ...proposals.keys, ...spent.keys};
    final envelopes = <Envelope>[];
    for (final c in categories) {
      final saved = stored[c];
      final limit = saved?.$1 ?? proposals[c] ?? 0;
      if (limit <= 0 && (spent[c] ?? 0) <= 0) continue;
      envelopes.add(Envelope(
        category: c,
        limit: limit,
        spent: spent[c] ?? 0,
        userSet: saved?.$2 ?? false,
        estimated: (saved?.$2 ?? false) ? false : months < confidentMonths,
      ));
    }
    envelopes.sort((a, b) => b.limit == a.limit ? b.spent.compareTo(a.spent) : b.limit.compareTo(a.limit));
    return EnvelopePlan(month: month, envelopes: envelopes, monthsOfHistory: months);
  }

  /// What counts against an envelope: real spending only. Self-transfers,
  /// card-bill payments and repayments are already set aside by the ledger,
  /// and a split bill costs the user their share, not the whole tab.
  static Map<String, Paise> spendByCategory(List<Txn> rows, MonthKey month) {
    final out = <String, Paise>{};
    for (final t in rows) {
      if (t.direction != TxnDirection.debit || t.exclusion != TxnExclusion.none) continue;
      if (!month.contains(t.occurredAt)) continue;
      final c = t.category;
      out[c] = (out[c] ?? 0) + t.effectivePaise;
    }
    return out;
  }

  /// A limit per category, from the median of the user's own completed
  /// months. The median, not the mean, because one holiday should not set
  /// the travel budget for the year.
  static Map<String, Paise> proposeLimits(List<Txn> rows, {required MonthKey upTo, int lookBack = 3}) {
    final months = <MonthKey>[];
    for (var m = upTo.previous, i = 0; i < lookBack; m = m.previous, i++) {
      months.add(m);
    }
    final byCategory = <String, List<Paise>>{};
    for (final m in months) {
      final spend = spendByCategory(rows, m);
      if (spend.isEmpty) continue; // a month with no data is not a zero month
      for (final e in spend.entries) {
        (byCategory[e.key] ??= []).add(e.value);
      }
    }
    final out = <String, Paise>{};
    for (final e in byCategory.entries) {
      final limit = roundUpToHundred(median(e.value));
      if (limit > 0) out[e.key] = limit;
    }
    return out;
  }

  /// Completed months in the history, up to but not including [upTo].
  static int monthsCovered(List<Txn> rows, {required MonthKey upTo}) {
    final seen = <String>{};
    for (final t in rows) {
      if (t.direction != TxnDirection.debit || t.exclusion != TxnExclusion.none) continue;
      final m = MonthKey.of(t.occurredAt);
      if (m.compareTo(upTo) >= 0) continue;
      seen.add(m.id);
    }
    return seen.length;
  }

  static Paise median(List<Paise> values) {
    if (values.isEmpty) return 0;
    final sorted = [...values]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) ~/ 2;
  }

  /// Budgets are round numbers; ₹4,163 is a measurement, not a decision.
  static Paise roundUpToHundred(Paise p) => p <= 0 ? 0 : ((p + 9999) ~/ 10000) * 10000;
}
