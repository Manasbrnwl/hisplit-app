import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/categories.dart';
import '../core/money.dart';
import '../sms/balance_parser.dart';
import '../sms/self_transfer.dart';
import '../sms/sms_channel.dart';
import '../core/sms_learning.dart';
import '../sms/sms_parser.dart';
import 'db/database.dart';

/// Turns raw SMS into ledger rows and serves the ledger back to the UI.
class LedgerRepository {
  LedgerRepository(this._db);
  final AppDatabase _db;

  /// Parses, dedupes and stores [messages]; returns the ids of the new
  /// transactions. Re-running on the same messages adds nothing.
  /// What the user has taught ([learner]) comes first: formats marked "not a
  /// payment" are skipped, taught formats are read with the learned rule.
  Future<List<int>> ingest(List<RawSms> messages, {SmsLearner? learner}) async {
    final added = <int>[];
    final hints = <int, bool>{}; // row id → SMS said "own account"
    await _db.transaction(() async {
      for (final m in messages) {
        final p = _read(m.sender, m.body, learner);
        if (p == null) continue;
        if (await _alreadyStored(m)) continue;
        final id = await _db.into(_db.transactions).insert(
              TransactionsCompanion.insert(
                amountPaise: p.amount,
                direction: p.direction,
                payee: p.payee,
                category: Value((learner?.categoryFor(p.payee) ?? p.category).name),
                bank: Value(p.bank),
                accountMask: Value(p.accountMask),
                counterpartyMask: Value(p.counterpartyMask),
                vpa: Value(p.vpa),
                refNo: Value(p.refNo),
                source: TxnSource.sms,
                smsSender: Value(m.sender),
                rawSms: Value(m.body),
                smsHash: Value(smsHash(m)),
                exclusion: Value(p.cardBillPayment ? TxnExclusion.cardBillPayment : TxnExclusion.none),
                occurredAt: m.at,
                // The same message usually states the balance it left behind;
                // the plan is built on that rather than on a guess.
                balanceAfterPaise: Value(BalanceParser.read(m.body)),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        if (id > 0) {
          added.add(id);
          if (p.ownAccountHint) hints[id] = true;
        }
      }
    });
    if (added.isNotEmpty) await _reclassifyTransfers(hints);
    return added;
  }

  /// How far apart two copies of the same message may be timestamped and
  /// still be the same message.
  ///
  /// The live receiver keeps the PDU timestamp; the inbox keeps when the
  /// system stored it. They differ by seconds, which was enough to give one
  /// message two [smsHash]es and slip a duplicate past the unique index. Two
  /// minutes is far more than that skew and far less than any gap between
  /// two genuinely identical bank messages.
  static const _sameMessageWindow = Duration(minutes: 2);

  /// True when this message is already in the ledger under a different
  /// timestamp. The hash alone cannot tell, because the hash includes the
  /// timestamp that differs.
  Future<bool> _alreadyStored(RawSms m) async {
    final from = m.at.subtract(_sameMessageWindow);
    final to = m.at.add(_sameMessageWindow);
    final near = await (_db.select(_db.transactions)
          ..where((t) =>
              t.smsSender.equals(m.sender) &
              t.occurredAt.isBiggerOrEqualValue(from) &
              t.occurredAt.isSmallerOrEqualValue(to)))
        .get();
    return near.any((t) => t.rawSms == m.body);
  }

  /// Removes rows that are the same bank message stored twice, keeping the
  /// first. Anything split, settled or edited by hand is left alone — a
  /// repair must never be the thing that loses work.
  ///
  /// Needed because re-importing the inbox used to duplicate every message
  /// that had also arrived live. Returns how many rows were removed.
  Future<int> removeDuplicates() async {
    return _db.transaction(() async {
      final matched = {for (final s in await _db.select(_db.settlements).get()) if (s.matchedTxnId != null) s.matchedTxnId!};
      final rows = await (_db.select(_db.transactions)
            ..where((t) => t.source.equalsValue(TxnSource.sms) & t.rawSms.isNotNull())
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();

      final kept = <Txn>[];
      final doomed = <int>[];
      for (final t in rows) {
        if (t.splitId != null || t.splitState == SplitState.split || matched.contains(t.id) || t.categoryByUser) {
          kept.add(t);
          continue;
        }
        final twin = kept.any((k) =>
            k.smsSender == t.smsSender &&
            k.rawSms == t.rawSms &&
            k.occurredAt.difference(t.occurredAt).abs() <= _sameMessageWindow);
        if (twin) {
          doomed.add(t.id);
        } else {
          kept.add(t);
        }
      }
      for (final id in doomed) {
        await (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();
      }
      return doomed.length;
    });
  }

  static ParsedSms? _read(String sender, String body, SmsLearner? learner) {
    final rules = SmsParser.parse(sender, body);
    return switch (learner?.decide(sender, body, byRules: rules)) {
      NotAPayment() => null,
      ReadWithLearning(:final parsed) => parsed,
      _ => rules,
    };
  }

  Future<void> delete(int id) => (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();

  /// A message the rules skipped, added with the values the user confirmed.
  Future<int> addTaught({required RawSms sms, required Paise amount, required String payee, required TxnDirection direction, required SpendCategory category}) =>
      _db.into(_db.transactions).insert(
            TransactionsCompanion.insert(
              amountPaise: amount,
              direction: direction,
              payee: payee.trim(),
              category: Value(category.name),
              categoryByUser: const Value(true),
              bank: Value(SmsParser.bankFrom(sms.sender, sms.body)),
              source: TxnSource.sms,
              smsSender: Value(sms.sender),
              rawSms: Value(sms.body),
              smsHash: Value(smsHash(sms)),
              occurredAt: sms.at,
            ),
            mode: InsertMode.insertOrIgnore,
          );

  Future<void> fixValues(int id, {required Paise amount, required String payee}) =>
      (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(TransactionsCompanion(amountPaise: Value(amount), payee: Value(payee.trim())));

  /// Which of these SMS are already in the ledger (by content hash).
  Future<Set<String>> knownHashes() async =>
      {for (final r in await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.smsHash])).get()) if (r.read(_db.transactions.smsHash) != null) r.read(_db.transactions.smsHash)!};

  /// Bump when the parser changes in a way that should fix rows already stored.
  // 9: petrol pumps named "<name> Filling Station" read as travel, not other.
  static const parserVersion = 9;

  /// Re-reads every stored bank SMS with the current parser. Fixes payees,
  /// account digits, automatic categories and card-bill payments, drops rows
  /// that turn out not to be money (ads, reward points, merchant receipts),
  /// then pairs self-transfers again. Leaves alone anything split, settled,
  /// or recategorised by the user. Returns how many rows changed.
  Future<int> reparseStored({SmsLearner? learner}) async {
    final hints = <int, bool>{};
    final changed = await _db.transaction(() async {
        var changed = 0;
        final matched = {for (final s in await _db.select(_db.settlements).get()) if (s.matchedTxnId != null) s.matchedTxnId!};
        final rows = await (_db.select(_db.transactions)..where((t) => t.source.equalsValue(TxnSource.sms) & t.rawSms.isNotNull())).get();
        for (final t in rows) {
          if (t.splitId != null || matched.contains(t.id)) continue;
          final p = _read(t.smsSender ?? '', t.rawSms!, learner);
          if (p == null) {
            await (_db.delete(_db.transactions)..where((x) => x.id.equals(t.id))).go();
            changed++;
            continue;
          }
          // Only an automatic category follows the new parser; a user's choice stays.
          final category = t.categoryByUser ? t.category : p.category.name;
          if (p.ownAccountHint) hints[t.id] = true;
          final exclusion = switch (t.exclusion) {
            TxnExclusion.none when p.cardBillPayment => TxnExclusion.cardBillPayment,
            // Re-paired below with the current rules, unless the SMS itself says so.
            TxnExclusion.selfTransfer when !p.ownAccountHint && p.counterpartyMask == null => TxnExclusion.none,
            // An older parser called a card purchase a bill payment.
            TxnExclusion.cardBillPayment when !p.cardBillPayment => TxnExclusion.none,
            final e => e,
          };
          final mask = p.accountMask ?? t.accountMask;
          if (p.payee == t.payee && category == t.category && exclusion == t.exclusion && mask == t.accountMask) continue;
          await (_db.update(_db.transactions)..where((x) => x.id.equals(t.id))).write(TransactionsCompanion(
            payee: Value(p.payee),
            category: Value(category),
            exclusion: Value(exclusion),
            accountMask: Value(mask),
          ));
          changed++;
        }
        return changed;
      });
    await _reclassifyTransfers(hints);
    return changed;
  }

  Future<void> addManual({required Paise amount, required String payee, required SpendCategory category, DateTime? at}) {
    return _db.into(_db.transactions).insert(TransactionsCompanion.insert(
          amountPaise: amount,
          direction: TxnDirection.debit,
          payee: payee.trim().isEmpty ? 'Cash' : payee.trim(),
          category: Value(category.name),
          source: TxnSource.manual,
          occurredAt: at ?? DateTime.now(),
        ));
  }

  Future<List<Txn>> range(DateTime from, DateTime to) => (_db.select(_db.transactions)
        ..where((t) => t.occurredAt.isBiggerOrEqualValue(from) & t.occurredAt.isSmallerThanValue(to))
        ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
      .get();

  Stream<List<Txn>> watchRange(DateTime from, DateTime to) {
    final q = _db.select(_db.transactions)
      ..where((t) => t.occurredAt.isBiggerOrEqualValue(from) & t.occurredAt.isSmallerThanValue(to))
      ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]);
    return q.watch();
  }

  Future<List<Txn>> byIds(List<int> ids) =>
      ids.isEmpty ? Future.value(const []) : (_db.select(_db.transactions)..where((t) => t.id.isIn(ids))).get();

  /// The row created from the SMS that [sender] sent at [at], if stored.
  Future<Txn?> findBySms(String sender, DateTime at) => (_db.select(_db.transactions)
        ..where((t) => t.smsSender.equals(sender) & t.occurredAt.equals(at))
        ..limit(1))
      .getSingleOrNull();

  Future<void> setSplitState(int id, SplitState state) =>
      (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(TransactionsCompanion(splitState: Value(state)));

  Future<void> setCategory(int id, SpendCategory category) =>
      (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(TransactionsCompanion(category: Value(category.name), categoryByUser: const Value(true)));

  /// The user overrides the automatic decision either way.
  Future<void> setCounted(int id, {required bool counted}) =>
      (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(exclusion: Value(counted ? TxnExclusion.none : TxnExclusion.selfTransfer)),
      );

  /// Re-runs the self-transfer rules over the last 45 days, so a credit that
  /// arrives a minute after its matching debit still gets paired.
  Future<void> _reclassifyTransfers(Map<int, bool> ownHints) async {
    final since = DateTime.now().subtract(const Duration(days: 45));
    final rows = await (_db.select(_db.transactions)
          ..where((t) => t.source.equalsValue(TxnSource.sms) & t.occurredAt.isBiggerOrEqualValue(since) & t.exclusion.equalsValue(TxnExclusion.none)))
        .get();
    final friends = await _db.select(_db.people).get();
    final ids = findSelfTransfers([
      for (final r in rows)
        TransferCandidate(
          id: r.id,
          amount: r.amountPaise,
          direction: r.direction,
          at: r.occurredAt,
          accountMask: r.accountMask,
          counterpartyMask: r.counterpartyMask,
          ownAccountHint: ownHints[r.id] ?? false,
          fromKnownPerson: r.direction == TxnDirection.credit && friends.any((p) => sameName(p.name, r.payee)),
        ),
    ]);
    if (ids.isEmpty) return;
    await (_db.update(_db.transactions)..where((t) => t.id.isIn(ids))).write(const TransactionsCompanion(exclusion: Value(TxnExclusion.selfTransfer)));
  }
}

/// FNV-1a 64-bit over sender, timestamp and body. Stable across app runs,
/// unlike String.hashCode. Native 64-bit ints wrap on overflow, as FNV expects.
String smsHash(RawSms m) {
  const prime = 0x100000001b3;
  var hash = 0xcbf29ce484222325;
  for (final b in utf8.encode('${m.sender}|${m.at.millisecondsSinceEpoch}|${m.body}')) {
    hash ^= b;
    hash *= prime;
  }
  return hash.toUnsigned(64).toRadixString(16);
}

/// "Tushar" and "Tushar Tomar" are the same person: every word of one name
/// appears in the other.
bool sameName(String a, String b) {
  List<String> words(String s) => s.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.length > 1).toList();
  final x = words(a), y = words(b);
  if (x.isEmpty || y.isEmpty) return false;
  return x.every(y.contains) || y.every(x.contains);
}
