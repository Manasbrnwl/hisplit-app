import 'package:flutter/foundation.dart';

import '../data/db/database.dart';

import 'money.dart';

enum InsightsPeriod {
  week('Week', 'this week', 'last week'),
  month('Month', 'this month', 'last month'),
  quarter('3 months', 'in 3 months', null);

  const InsightsPeriod(this.label, this.phrase, this.previousPhrase);
  final String label;
  final String phrase; // "Spent this month"
  final String? previousPhrase; // null: no fair comparison

  /// Start of the current period. Weeks start on Monday.
  DateTime start(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      InsightsPeriod.week => today.subtract(Duration(days: today.weekday - 1)),
      InsightsPeriod.month => DateTime(now.year, now.month),
      InsightsPeriod.quarter => DateTime(now.year, now.month - 2),
    };
  }

  /// The same stretch of the previous period, up to the same point in it,
  /// so mid-month isn't compared against a whole month.
  (DateTime, DateTime)? previous(DateTime now) => switch (this) {
        InsightsPeriod.week => (start(now).subtract(const Duration(days: 7)), now.subtract(const Duration(days: 7))),
        InsightsPeriod.month => (
            DateTime(now.year, now.month - 1),
            // Clamp: 31 March compares against the end of February.
            DateTime(now.year, now.month - 1, now.day, now.hour, now.minute).isAfter(DateTime(now.year, now.month))
                ? DateTime(now.year, now.month)
                : DateTime(now.year, now.month - 1, now.day, now.hour, now.minute),
          ),
        InsightsPeriod.quarter => null,
      };
}

@immutable
class CategorySlice {
  const CategorySlice(this.category, this.amount, this.count);

  /// The category id. The name and colour come from the user's own
  /// categories at render time, so a rename shows up here too.
  final String category;
  final Paise amount;
  final int count;
}

@immutable
class InsightsSummary {
  const InsightsSummary({
    required this.total,
    required this.slices,
    required this.notCounted,
    required this.notCountedCount,
    required this.moneyIn,
    this.previousTotal,
  });

  /// Counted spend: the user's share of split bills, nothing set aside.
  final Paise total;

  /// Biggest first.
  final List<CategorySlice> slices;

  /// Self-transfers and card-bill payments, kept out of [total].
  final Paise notCounted;
  final int notCountedCount;

  /// Counted money in (repayments are settlements, not income).
  final Paise moneyIn;

  /// Same stretch of the previous period, when there is a fair one.
  final Paise? previousTotal;

  bool get isEmpty => total == 0;

  static InsightsSummary compute(List<Txn> rows, {required DateTime from, DateTime? previousFrom, DateTime? previousTo}) {
    var total = 0;
    var notCounted = 0;
    var notCountedCount = 0;
    var moneyIn = 0;
    var previous = 0;
    final byCat = <String, (int, int)>{};

    for (final t in rows) {
      final inCurrent = !t.occurredAt.isBefore(from);
      final inPrevious = previousFrom != null && previousTo != null && !t.occurredAt.isBefore(previousFrom) && t.occurredAt.isBefore(previousTo);
      final counted = t.exclusion == TxnExclusion.none;

      if (t.direction == TxnDirection.debit) {
        if (inPrevious && counted) previous += t.effectivePaise;
        if (!inCurrent) continue;
        if (!counted) {
          notCounted += t.amountPaise;
          notCountedCount++;
          continue;
        }
        total += t.effectivePaise;
        final cat = t.category;
        final (a, n) = byCat[cat] ?? (0, 0);
        byCat[cat] = (a + t.effectivePaise, n + 1);
      } else if (inCurrent && counted) {
        moneyIn += t.amountPaise;
      }
    }

    final slices = [
      for (final e in byCat.entries)
        if (e.value.$1 > 0) CategorySlice(e.key, e.value.$1, e.value.$2),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    return InsightsSummary(
      total: total,
      slices: slices,
      notCounted: notCounted,
      notCountedCount: notCountedCount,
      moneyIn: moneyIn,
      previousTotal: previousFrom == null ? null : previous,
    );
  }
}

/// Whole-number percentages that add up to exactly 100 (largest remainder),
/// so the tiles never show 34% + 33% + 32%.
List<int> wholePercents(List<int> amounts) {
  final total = amounts.fold<int>(0, (a, b) => a + b);
  if (total == 0) return [for (final _ in amounts) 0];
  final raw = [for (final a in amounts) a * 100 / total];
  final out = [for (final r in raw) r.floor()];
  var left = 100 - out.fold<int>(0, (a, b) => a + b);
  final order = [for (var i = 0; i < raw.length; i++) i]..sort((a, b) => (raw[b] - out[b]).compareTo(raw[a] - out[a]));
  for (final i in order) {
    if (left-- <= 0) break;
    out[i]++;
  }
  return out;
}

/// Where money moved: a bank account or card (bank + last digits), or cash.
@immutable
class AccountRef {
  const AccountRef({this.bank, this.mask, this.cash = false});
  static const cashAccount = AccountRef(cash: true);

  final String? bank;
  final String? mask;
  final bool cash;

  static AccountRef of(Txn t) => t.source == TxnSource.manual ? cashAccount : AccountRef(bank: t.bank, mask: t.accountMask);

  String get label => cash ? 'Cash' : [bank ?? 'Bank', if (mask != null) '••$mask'].join(' ');
  String get short => cash ? 'Cash' : (bank ?? 'Bank');

  @override
  bool operator ==(Object other) => other is AccountRef && other.bank == bank && other.mask == mask && other.cash == cash;
  @override
  int get hashCode => Object.hash(bank, mask, cash);
}

@immutable
class AccountSlice {
  const AccountSlice(this.account, {required this.spent, required this.moneyIn, required this.count});
  final AccountRef account;
  final Paise spent; // counted, the user's share
  final Paise moneyIn; // counted credits
  final int count;
}

/// Every account with activity since [from], busiest spender first, cash last.
List<AccountSlice> accountsSince(List<Txn> rows, DateTime from) {
  final acc = <AccountRef, (int, int, int)>{};
  for (final t in rows) {
    if (t.occurredAt.isBefore(from)) continue;
    final a = AccountRef.of(t);
    final (spent, moneyIn, n) = acc[a] ?? (0, 0, 0);
    final counted = t.exclusion == TxnExclusion.none;
    acc[a] = (
      spent + (counted && t.direction == TxnDirection.debit ? t.effectivePaise : 0),
      moneyIn + (counted && t.direction == TxnDirection.credit ? t.amountPaise : 0),
      n + 1,
    );
  }
  return [
    for (final e in acc.entries)
      // Only set-aside rows (a card-bill credit, a transfer) isn't an account worth a chip.
      if (e.value.$1 > 0 || e.value.$2 > 0) AccountSlice(e.key, spent: e.value.$1, moneyIn: e.value.$2, count: e.value.$3),
  ]
    ..sort((a, b) => a.account.cash != b.account.cash ? (a.account.cash ? 1 : -1) : b.spent.compareTo(a.spent));
}
