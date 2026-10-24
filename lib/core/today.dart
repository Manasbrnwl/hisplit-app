import 'package:flutter/foundation.dart';

import '../data/db/database.dart';
import 'categories.dart';
import 'money.dart';

/// Everything Home shows about today, computed from ledger rows. Pure so the
/// budget maths is unit-tested.
@immutable
class TodaySummary {
  const TodaySummary({
    required this.budget,
    required this.spent,
    required this.rows,
    required this.splitSuggestion,
  });

  final Paise budget;
  final Paise spent;
  final List<Txn> rows; // all of today's rows, newest first
  /// The payment Home offers to split, if any.
  final Txn? splitSuggestion;

  Paise get left => budget - spent;
  bool get overBudget => left < 0;
  double get used => budget <= 0 ? 0 : (spent / budget).clamp(0.0, 1.0);

  /// Categories where a large bill is usually shared.
  static const _shareable = {SpendCategory.food, SpendCategory.entertainment, SpendCategory.travel};
  static const suggestAbove = 80000; // ₹800

  static TodaySummary compute({required List<Txn> today, required Paise budget}) {
    var spent = 0;
    for (final t in today) {
      if (t.direction == TxnDirection.debit && t.exclusion == TxnExclusion.none) spent += t.effectivePaise;
    }
    Txn? suggestion;
    for (final t in today) {
      final eligible = t.direction == TxnDirection.debit &&
          t.exclusion == TxnExclusion.none &&
          (t.splitState == SplitState.pending ||
              (t.splitState == SplitState.none &&
                  t.amountPaise >= suggestAbove &&
                  _shareable.contains(SpendCategory.fromId(t.category))));
      if (!eligible) continue;
      // A bill the user already chose to split wins; otherwise the largest.
      final better = suggestion == null ||
          (t.splitState == SplitState.pending && suggestion.splitState != SplitState.pending) ||
          (t.splitState == suggestion.splitState && t.amountPaise > suggestion.amountPaise);
      if (better) suggestion = t;
    }
    return TodaySummary(budget: budget, spent: spent, rows: today, splitSuggestion: suggestion);
  }
}
