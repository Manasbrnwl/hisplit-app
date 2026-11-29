import 'package:flutter/foundation.dart';

import '../data/db/database.dart';
import 'money.dart';

/// How far back a group's spending is counted.
enum GroupPeriod {
  week('Last 7 days', 7),
  month('Last 30 days', 30),
  quarter('Last 90 days', 90),
  all('Everything', null);

  const GroupPeriod(this.label, this.days);

  final String label;
  final int? days;

  DateTime? startOn(DateTime now) {
    final d = days;
    if (d == null) return null;
    // From the start of the day d days ago, so "last 7 days" means seven
    // whole days and not "168 hours, so this morning's lunch is out".
    final midnight = DateTime(now.year, now.month, now.day);
    return midnight.subtract(Duration(days: d - 1));
  }
}

/// What one person's share of a group's bills comes to.
@immutable
class MemberShare {
  const MemberShare({required this.personId, required this.amount, required this.count});

  /// Null for the user themselves.
  final int? personId;
  final Paise amount;
  final int count;
}

/// What a group has spent over a stretch of time.
///
/// [total] is the whole of every bill split in this group; [mine] is the
/// user's share of them. Both are reported because they answer different
/// questions — what the trip cost, and what it cost you — and showing only
/// one of them is how a group total gets mistaken for a personal one.
@immutable
class GroupSpend {
  const GroupSpend({
    required this.total,
    required this.mine,
    required this.count,
    required this.byMember,
    required this.largest,
  });

  final Paise total;
  final Paise mine;

  /// How many bills were split in this group in the period.
  final int count;

  /// Each member's share, biggest first, the user included.
  final List<MemberShare> byMember;

  /// The biggest single bill, for the line that names it.
  final Split? largest;

  bool get isEmpty => count == 0;

  static GroupSpend compute({
    required List<Split> splits,
    required List<SplitShare> shares,
    required int groupId,
    required DateTime now,
    required GroupPeriod period,
  }) {
    final from = period.startOn(now);
    final inPeriod = [
      for (final s in splits)
        if (s.groupId == groupId && (from == null || !s.createdAt.isBefore(from))) s,
    ];
    if (inPeriod.isEmpty) {
      return const GroupSpend(total: 0, mine: 0, count: 0, byMember: [], largest: null);
    }

    final ids = {for (final s in inPeriod) s.id};
    var total = 0, mine = 0;
    final per = <int, (int, int)>{};
    for (final s in inPeriod) {
      total += s.totalPaise;
      mine += s.mySharePaise;
    }
    for (final sh in shares) {
      if (!ids.contains(sh.splitId)) continue;
      final (a, n) = per[sh.personId] ?? (0, 0);
      per[sh.personId] = (a + sh.amountPaise, n + 1);
    }

    final byMember = <MemberShare>[
      MemberShare(personId: null, amount: mine, count: inPeriod.length),
      for (final e in per.entries) MemberShare(personId: e.key, amount: e.value.$1, count: e.value.$2),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final largest = inPeriod.reduce((a, b) => b.totalPaise > a.totalPaise ? b : a);
    return GroupSpend(total: total, mine: mine, count: inPeriod.length, byMember: byMember, largest: largest);
  }
}
