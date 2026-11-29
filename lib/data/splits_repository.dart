import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/balances.dart';
import '../core/categories.dart';
import '../core/money.dart';
import '../core/repayment_match.dart';
import '../core/split_math.dart';
import 'db/database.dart';

@immutable
class GroupWithMembers {
  const GroupWithMembers(this.group, this.members);
  final Group group;
  final List<PeopleData> members;
}

/// One line in a friend's history: a split or a repayment.
@immutable
class HistoryEntry {
  const HistoryEntry({required this.at, required this.title, required this.subtitle, required this.delta, this.settlementId, this.autoMatched = false, this.reminderChannel});
  final DateTime at;
  final String title;
  final String subtitle;

  /// Change to what they owe the user. Positive: they owe more.
  /// For a reminder it's the amount asked for, and the balance doesn't move.
  final Paise delta;
  final int? settlementId; // repayments can be undone
  final bool autoMatched;
  final String? reminderChannel; // "gmail" | "share"; set only on reminders

  bool get isReminder => reminderChannel != null;
}

/// A repayment Hisplit matched on its own, surfaced so the UI can tell the user.
@immutable
class AutoSettlement {
  const AutoSettlement({required this.person, required this.amount});
  final PeopleData person;
  final Paise amount;
}

class SplitsRepository {
  SplitsRepository(this._db);
  final AppDatabase _db;

  // ── People & groups ─────────────────────────────────────────────────────

  Stream<List<PeopleData>> watchPeople() =>
      (_db.select(_db.people)..orderBy([(p) => OrderingTerm.asc(p.name)])).watch();

  Future<int> addPerson({required String name, String? upiId, String? email, String? phone}) =>
      _db.into(_db.people).insert(PeopleCompanion.insert(
            name: name.trim(),
            upiId: Value(_blankToNull(upiId)?.toLowerCase()),
            email: Value(_blankToNull(email)?.toLowerCase()),
            phone: Value(_blankToNull(phone)),
          ));

  Future<void> updatePerson(int id, {String? upiId, String? email}) =>
      (_db.update(_db.people)..where((p) => p.id.equals(id))).write(PeopleCompanion(
        upiId: upiId == null ? const Value.absent() : Value(_blankToNull(upiId)?.toLowerCase()),
        email: email == null ? const Value.absent() : Value(_blankToNull(email)?.toLowerCase()),
      ));

  // Each watcher needs its own SQL text: Drift shares streams for identical
  // queries, and a shared "SELECT 1" would only fire for the first caller's tables.
  Stream<List<GroupWithMembers>> watchGroups() => _db
      .customSelect('SELECT 1 AS groups_changed', readsFrom: {_db.groups, _db.groupMembers, _db.people})
      .watch()
      .asyncMap((_) => _groups());

  Future<List<GroupWithMembers>> _groups() async {
    final groups = await (_db.select(_db.groups)..orderBy([(g) => OrderingTerm.asc(g.name)])).get();
    final links = await _db.select(_db.groupMembers).get();
    final people = {for (final p in await _db.select(_db.people).get()) p.id: p};
    return [
      for (final g in groups)
        GroupWithMembers(g, [for (final l in links.where((l) => l.groupId == g.id)) if (people[l.personId] != null) people[l.personId]!]),
    ];
  }

  Future<int> addGroup(String name, List<int> memberIds) => _db.transaction(() async {
        final id = await _db.into(_db.groups).insert(GroupsCompanion.insert(name: name.trim()));
        for (final m in memberIds) {
          await _db.into(_db.groupMembers).insert(GroupMembersCompanion.insert(groupId: id, personId: m));
        }
        return id;
      });

  Future<void> renameGroup(int id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    await (_db.update(_db.groups)..where((g) => g.id.equals(id))).write(GroupsCompanion(name: Value(clean)));
  }

  /// Sets exactly who is in a group, adding and removing as needed.
  ///
  /// Removing someone leaves every split they were part of untouched: they
  /// owe what they already owed. A group is who you are splitting with from
  /// now on, not a record of who was on the trip.
  Future<void> setGroupMembers(int id, List<int> memberIds) => _db.transaction(() async {
        final want = memberIds.toSet();
        final have = {
          for (final l in await (_db.select(_db.groupMembers)..where((m) => m.groupId.equals(id))).get()) l.personId,
        };
        for (final add in want.difference(have)) {
          await _db.into(_db.groupMembers).insert(GroupMembersCompanion.insert(groupId: id, personId: add));
        }
        final gone = have.difference(want);
        if (gone.isNotEmpty) {
          await (_db.delete(_db.groupMembers)..where((m) => m.groupId.equals(id) & m.personId.isIn(gone))).go();
        }
      });

  /// Removes the group. Its splits stay, and keep every share and balance
  /// they carried; they simply stop belonging to a group. Deleting a trip
  /// from your list is not the same as saying the trip never happened.
  Future<void> deleteGroup(int id) => _db.transaction(() async {
        await (_db.update(_db.splits)..where((s) => s.groupId.equals(id)))
            .write(const SplitsCompanion(groupId: Value(null)));
        await (_db.delete(_db.groupMembers)..where((m) => m.groupId.equals(id))).go();
        await (_db.delete(_db.groups)..where((g) => g.id.equals(id))).go();
      });

  /// Every split and share, for working out what a group has spent.
  Stream<(List<Split>, List<SplitShare>)> watchSplitsAndShares() => _db
      .customSelect('SELECT 1 AS splits_changed', readsFrom: {_db.splits, _db.splitShares})
      .watch()
      .asyncMap((_) async => (await _db.select(_db.splits).get(), await _db.select(_db.splitShares).get()));

  // ── Splitting ───────────────────────────────────────────────────────────

  /// Records a split. With [txn], the user paid that bank/cash payment and
  /// their spend becomes their share. Without it, it's a bill someone else
  /// paid (or the user paid outside Hisplit), described by [title].
  Future<int> createSplit({
    Txn? txn,
    required String title,
    required Paise total,
    required SplitMethod method,
    required SplitResult result,
    int? payerPersonId,
    int? groupId,
  }) {
    assert(result.isValid);
    return _db.transaction(() async {
      final splitId = await _db.into(_db.splits).insert(SplitsCompanion.insert(
            groupId: Value(groupId),
            payerPersonId: Value(payerPersonId),
            title: Value(title),
            method: method,
            totalPaise: total,
            mySharePaise: result.mine,
            createdAt: txn?.occurredAt ?? DateTime.now(),
          ));
      for (final e in result.shares.entries) {
        if (e.key == null || e.value == 0) continue;
        await _db.into(_db.splitShares).insert(SplitSharesCompanion.insert(splitId: splitId, personId: e.key!, amountPaise: e.value));
      }
      if (txn != null) {
        await (_db.update(_db.transactions)..where((t) => t.id.equals(txn.id))).write(TransactionsCompanion(
          splitId: Value(splitId),
          splitState: const Value(SplitState.split),
          mySharePaise: Value(result.mine),
        ));
      }
      return splitId;
    });
  }

  // ── Balances & history ──────────────────────────────────────────────────

  Stream<Map<int, Paise>> watchBalances() => _db
      .customSelect('SELECT 1 AS balances_changed', readsFrom: {_db.splits, _db.splitShares, _db.settlements})
      .watch()
      .asyncMap((_) => balances());

  Future<Map<int, Paise>> balances() async {
    final splits = await _db.select(_db.splits).get();
    final shares = await _db.select(_db.splitShares).get();
    final settlements = await _db.select(_db.settlements).get();
    return computeBalances(
      [
        for (final s in splits)
          SplitFact(
            payerPersonId: s.payerPersonId,
            myShare: s.mySharePaise,
            othersShares: {for (final sh in shares.where((x) => x.splitId == s.id)) sh.personId: sh.amountPaise},
          ),
      ],
      [for (final st in settlements) SettlementFact(personId: st.personId, amount: st.amountPaise)],
    );
  }

  Stream<List<HistoryEntry>> watchHistory(int personId) => _db
      .customSelect('SELECT ? AS history_changed', variables: [Variable.withInt(personId)], readsFrom: {_db.splits, _db.splitShares, _db.settlements, _db.transactions, _db.reminders})
      .watch()
      .asyncMap((_) => _history(personId));

  Future<List<HistoryEntry>> _history(int personId) async {
    final out = <HistoryEntry>[];
    final splits = await _db.select(_db.splits).get();
    final shares = await (_db.select(_db.splitShares)..where((s) => s.personId.equals(personId))).get();
    final txnBySplit = {
      for (final t in await (_db.select(_db.transactions)..where((t) => t.splitId.isNotNull())).get()) t.splitId!: t,
    };
    String titleOf(Split s) => s.title.isNotEmpty ? s.title : (txnBySplit[s.id]?.payee ?? 'Shared bill');

    for (final s in splits) {
      final mine = shares.where((x) => x.splitId == s.id).firstOrNull;
      if (s.payerPersonId == null && mine != null) {
        out.add(HistoryEntry(at: s.createdAt, title: titleOf(s), subtitle: 'You paid ${formatInr(s.totalPaise)}', delta: mine.amountPaise));
      } else if (s.payerPersonId == personId) {
        out.add(HistoryEntry(at: s.createdAt, title: titleOf(s), subtitle: 'They paid ${formatInr(s.totalPaise)}', delta: -s.mySharePaise));
      }
    }
    for (final st in await (_db.select(_db.settlements)..where((s) => s.personId.equals(personId))).get()) {
      final auto = st.matchedTxnId != null;
      out.add(HistoryEntry(
        at: st.settledAt,
        title: st.amountPaise > 0 ? 'Paid you back' : 'You paid them',
        subtitle: auto ? 'Matched from UPI SMS' : 'Recorded by you',
        delta: -st.amountPaise,
        settlementId: st.id,
        autoMatched: auto,
      ));
    }
    for (final r in await (_db.select(_db.reminders)..where((r) => r.personId.equals(personId))).get()) {
      out.add(HistoryEntry(
        at: r.sentAt,
        title: 'Reminder sent',
        subtitle: r.channel == 'gmail' ? 'From your Gmail' : 'Shared from your phone',
        delta: r.amountPaise,
        reminderChannel: r.channel,
      ));
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  // ── Reminders ───────────────────────────────────────────────────────────

  Future<void> recordReminder({required int personId, required Paise amount, required String channel}) =>
      _db.into(_db.reminders).insert(RemindersCompanion.insert(personId: personId, amountPaise: amount, channel: channel, sentAt: DateTime.now()));

  /// personId → when they were last reminded.
  Stream<Map<int, DateTime>> watchLastReminded() => _db.select(_db.reminders).watch().map((rows) {
        final out = <int, DateTime>{};
        for (final r in rows) {
          final prev = out[r.personId];
          if (prev == null || r.sentAt.isAfter(prev)) out[r.personId] = r.sentAt;
        }
        return out;
      });

  /// Positive [amount]: they paid the user. Negative: the user paid them.
  Future<void> recordSettlement({required int personId, required Paise amount, int? matchedTxnId}) =>
      _db.into(_db.settlements).insert(SettlementsCompanion.insert(
            personId: personId,
            amountPaise: amount,
            matchedTxnId: Value(matchedTxnId),
            settledAt: DateTime.now(),
          ));

  /// Undo a repayment. An auto-matched one goes back to being a normal credit.
  Future<void> deleteSettlement(int id) => _db.transaction(() async {
        final st = await (_db.select(_db.settlements)..where((s) => s.id.equals(id))).getSingleOrNull();
        if (st == null) return;
        if (st.matchedTxnId != null) {
          await (_db.update(_db.transactions)..where((t) => t.id.equals(st.matchedTxnId!)))
              .write(const TransactionsCompanion(exclusion: Value(TxnExclusion.none)));
        }
        await (_db.delete(_db.settlements)..where((s) => s.id.equals(id))).go();
      });

  /// Looks at newly stored credits and settles the balance of whoever they
  /// came from. Returns what was matched so the UI can say so.
  Future<List<AutoSettlement>> reconcileCredits(List<int> txnIds) async {
    if (txnIds.isEmpty) return const [];
    final credits = await (_db.select(_db.transactions)
          ..where((t) => t.id.isIn(txnIds) & t.direction.equalsValue(TxnDirection.credit) & t.exclusion.equalsValue(TxnExclusion.none)))
        .get();
    if (credits.isEmpty) return const [];
    final people = await _db.select(_db.people).get();
    if (people.isEmpty) return const [];

    final matched = <AutoSettlement>[];
    for (final c in credits) {
      final bal = await balances();
      final id = matchRepayment(
        payerName: c.payee,
        payerVpa: c.vpa,
        amount: c.amountPaise,
        people: [for (final p in people) PersonRef(id: p.id, name: p.name, upiId: p.upiId)],
        balances: bal,
      );
      if (id == null) continue;
      final person = people.firstWhere((p) => p.id == id);
      await _db.transaction(() async {
        await recordSettlement(personId: id, amount: c.amountPaise, matchedTxnId: c.id);
        await (_db.update(_db.transactions)..where((t) => t.id.equals(c.id))).write(TransactionsCompanion(
          exclusion: const Value(TxnExclusion.repayment),
          category: Value(SpendCategory.people.name),
        ));
        // Learn their UPI ID so the next repayment matches exactly.
        if (person.upiId == null && c.vpa != null) await updatePerson(id, upiId: c.vpa);
      });
      matched.add(AutoSettlement(person: person, amount: c.amountPaise));
    }
    return matched;
  }
}

String? _blankToNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
