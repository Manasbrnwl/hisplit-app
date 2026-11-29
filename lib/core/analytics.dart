import 'package:flutter/foundation.dart';

import '../data/db/database.dart';
import 'insights.dart';
import 'money.dart';
import 'pay_type.dart';

/// How far back a breakdown looks.
enum AnalyticsPeriod {
  week('This week'),
  month('This month'),
  quarter('3 months'),
  year('12 months'),
  all('Everything');

  const AnalyticsPeriod(this.label);

  final String label;

  /// The first instant included. Null for [all].
  DateTime? startOn(DateTime now) => switch (this) {
        AnalyticsPeriod.week => DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1)),
        AnalyticsPeriod.month => DateTime(now.year, now.month),
        AnalyticsPeriod.quarter => DateTime(now.year, now.month - 2),
        AnalyticsPeriod.year => DateTime(now.year, now.month - 11),
        AnalyticsPeriod.all => null,
      };
}

/// Everything the user has narrowed to, all at once.
///
/// They compose on purpose: "card spending on food in the last three months"
/// is one question, not three screens. Each field is null for "all of them",
/// so an empty filter is the whole ledger and nothing has to special-case
/// the starting state.
@immutable
class AnalyticsFilter {
  const AnalyticsFilter({
    this.period = AnalyticsPeriod.month,
    this.account,
    this.category,
    this.payType,
    this.merchant,
  });

  final AnalyticsPeriod period;
  final AccountRef? account;
  final String? category;
  final PayType? payType;

  /// An exact payee. Set by tapping a merchant row.
  final String? merchant;

  AnalyticsFilter copyWith({
    AnalyticsPeriod? period,
    AccountRef? account,
    String? category,
    PayType? payType,
    String? merchant,
    bool clearAccount = false,
    bool clearCategory = false,
    bool clearPayType = false,
    bool clearMerchant = false,
  }) =>
      AnalyticsFilter(
        period: period ?? this.period,
        account: clearAccount ? null : (account ?? this.account),
        category: clearCategory ? null : (category ?? this.category),
        payType: clearPayType ? null : (payType ?? this.payType),
        merchant: clearMerchant ? null : (merchant ?? this.merchant),
      );

  /// How many narrowings are on, so the screen can say "3 filters" and offer
  /// to drop them all without the user hunting for each one.
  int get activeCount =>
      (account == null ? 0 : 1) + (category == null ? 0 : 1) + (payType == null ? 0 : 1) + (merchant == null ? 0 : 1);

  bool get isWide => activeCount == 0;

  /// Does this row survive the filter? The period is applied separately, so
  /// a breakdown can hold the period steady while varying one dimension.
  bool admits(Txn t, {required DateTime now}) {
    final from = period.startOn(now);
    if (from != null && t.occurredAt.isBefore(from)) return false;
    if (account != null && AccountRef.of(t) != account) return false;
    if (category != null && t.category != category) return false;
    if (payType != null && payTypeOf(t) != payType) return false;
    if (merchant != null && t.payee != merchant) return false;
    return true;
  }
}

/// One line of a breakdown: a thing, what it cost, and how many payments.
@immutable
class Breakdown<T> {
  const Breakdown(this.key, this.amount, this.count);

  final T key;
  final Paise amount;
  final int count;
}

/// Everything the Analytics screen reads, computed in one pass.
///
/// Counted spending only: self-transfers, card-bill payments and repayments
/// are set aside by the ledger so the same rupee is never counted twice, and
/// a split bill costs the user their share rather than the whole tab. The
/// set-aside total is reported rather than hidden, because a figure that
/// quietly excludes things is a figure nobody can check.
@immutable
class AnalyticsResult {
  const AnalyticsResult({
    required this.total,
    required this.count,
    required this.moneyIn,
    required this.notCounted,
    required this.notCountedCount,
    required this.byCategory,
    required this.byPayType,
    required this.byMerchant,
    required this.byAccount,
    required this.byDay,
  });

  final Paise total;
  final int count;
  final Paise moneyIn;
  final Paise notCounted;
  final int notCountedCount;

  /// Each biggest first.
  final List<Breakdown<String>> byCategory;
  final List<Breakdown<PayType>> byPayType;
  final List<Breakdown<String>> byMerchant;
  final List<Breakdown<AccountRef>> byAccount;

  /// Oldest day first, so a chart reads left to right.
  final List<Breakdown<DateTime>> byDay;

  bool get isEmpty => count == 0 && notCountedCount == 0;

  /// What share of the total one line is, as a whole percent.
  int percentOf(Paise amount) => total <= 0 ? 0 : ((amount * 100) / total).round();

  static List<Breakdown<K>> _rank<K>(Map<K, (int, int)> m) {
    final out = [for (final e in m.entries) Breakdown(e.key, e.value.$1, e.value.$2)];
    out.sort((a, b) => b.amount.compareTo(a.amount));
    return out;
  }

  static AnalyticsResult compute(
    List<Txn> rows, {
    required AnalyticsFilter filter,
    required DateTime now,
    int topMerchants = 12,
  }) {
    var total = 0, count = 0, moneyIn = 0, notCounted = 0, notCountedCount = 0;
    final cats = <String, (int, int)>{};
    final types = <PayType, (int, int)>{};
    final merchants = <String, (int, int)>{};
    final accounts = <AccountRef, (int, int)>{};
    final days = <DateTime, (int, int)>{};

    void add<K>(Map<K, (int, int)> m, K k, Paise amount) {
      final (a, n) = m[k] ?? (0, 0);
      m[k] = (a + amount, n + 1);
    }

    for (final t in rows) {
      if (!filter.admits(t, now: now)) continue;

      if (t.exclusion != TxnExclusion.none) {
        // Counted on its own line, in full: this is money that moved, and
        // the user is entitled to see how much was set aside and why.
        if (t.direction == TxnDirection.debit) {
          notCounted += t.amountPaise;
          notCountedCount++;
        }
        continue;
      }
      if (t.direction == TxnDirection.credit) {
        moneyIn += t.amountPaise;
        continue;
      }

      final amount = t.effectivePaise;
      total += amount;
      count++;
      add(cats, t.category, amount);
      add(types, payTypeOf(t), amount);
      add(merchants, t.payee, amount);
      add(accounts, AccountRef.of(t), amount);
      add(days, DateTime(t.occurredAt.year, t.occurredAt.month, t.occurredAt.day), amount);
    }

    final ranked = _rank(merchants);
    final byDay = _rank(days)..sort((a, b) => a.key.compareTo(b.key));

    return AnalyticsResult(
      total: total,
      count: count,
      moneyIn: moneyIn,
      notCounted: notCounted,
      notCountedCount: notCountedCount,
      byCategory: _rank(cats),
      byPayType: _rank(types),
      byMerchant: ranked.length <= topMerchants ? ranked : ranked.sublist(0, topMerchants),
      byAccount: _rank(accounts),
      byDay: byDay,
    );
  }
}
