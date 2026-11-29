import 'package:drift/drift.dart';

import '../core/money.dart';
import '../core/month.dart';
import '../sms/balance_parser.dart';
import 'db/database.dart';

/// Envelopes, goals and the month plan. Reads and writes only — every
/// calculation lives in `core/envelopes.dart`, `core/goals.dart` and
/// `core/plan.dart`, where it is unit-tested.
class PlanRepository {
  PlanRepository(this._db);
  final AppDatabase _db;

  // ---- envelopes ----------------------------------------------------------

  Stream<List<EnvelopeRow>> watchEnvelopes(MonthKey month) =>
      (_db.select(_db.envelopes)..where((e) => e.month.equals(month.id))).watch();

  /// Saves a limit the user chose. Always `userSet`: once someone has set a
  /// number themselves, a later proposal must never overwrite it.
  Future<void> setLimit({required MonthKey month, required String category, required Paise limit}) async {
    final existing = await (_db.select(_db.envelopes)
          ..where((e) => e.month.equals(month.id) & e.category.equals(category)))
        .getSingleOrNull();
    if (existing == null) {
      await _db.into(_db.envelopes).insert(EnvelopesCompanion.insert(
            category: category,
            month: month.id,
            limitPaise: limit,
            userSet: const Value(true),
          ));
    } else {
      await (_db.update(_db.envelopes)..where((e) => e.id.equals(existing.id)))
          .write(EnvelopesCompanion(limitPaise: Value(limit), userSet: const Value(true)));
    }
  }

  Future<void> clearLimit({required MonthKey month, required String category}) =>
      (_db.delete(_db.envelopes)..where((e) => e.month.equals(month.id) & e.category.equals(category))).go();

  /// Copies last month's limits forward, so a user who tuned their plan once
  /// does not have to do it again every month. Never overwrites a limit the
  /// new month already has.
  /// How many limits [carryForward] would copy, without copying them. The
  /// offer has to say a real number or it is asking the user to agree to
  /// something they cannot see.
  Future<int> carryForwardCount(MonthKey into) async {
    final previous = await (_db.select(_db.envelopes)..where((e) => e.month.equals(into.previous.id))).get();
    if (previous.isEmpty) return 0;
    final existing = await (_db.select(_db.envelopes)..where((e) => e.month.equals(into.id))).get();
    final taken = {for (final e in existing) e.category};
    return previous.where((e) => e.userSet && !taken.contains(e.category)).length;
  }

  Future<int> carryForward(MonthKey into) async {
    final previous = await (_db.select(_db.envelopes)..where((e) => e.month.equals(into.previous.id))).get();
    if (previous.isEmpty) return 0;
    final existing = await (_db.select(_db.envelopes)..where((e) => e.month.equals(into.id))).get();
    final taken = {for (final e in existing) e.category};
    var copied = 0;
    await _db.batch((b) {
      for (final e in previous) {
        if (!e.userSet || taken.contains(e.category)) continue;
        b.insert(
          _db.envelopes,
          EnvelopesCompanion.insert(category: e.category, month: into.id, limitPaise: e.limitPaise, userSet: const Value(true)),
        );
        copied++;
      }
    });
    return copied;
  }

  // ---- goals --------------------------------------------------------------

  Stream<List<Goal>> watchGoals() =>
      (_db.select(_db.goals)..orderBy([(g) => OrderingTerm.asc(g.targetDate)])).watch();

  Stream<List<GoalDeposit>> watchDeposits() => _db.select(_db.goalDeposits).watch();

  Future<int> addGoal({required String name, required Paise target, required DateTime targetDate}) =>
      _db.into(_db.goals).insert(GoalsCompanion.insert(
            name: name.trim(),
            targetPaise: target,
            targetDate: targetDate,
            createdAt: DateTime.now(),
          ));

  Future<void> updateGoal({required int id, String? name, Paise? target, DateTime? targetDate}) =>
      (_db.update(_db.goals)..where((g) => g.id.equals(id))).write(GoalsCompanion(
        name: name == null ? const Value.absent() : Value(name.trim()),
        targetPaise: target == null ? const Value.absent() : Value(target),
        targetDate: targetDate == null ? const Value.absent() : Value(targetDate),
      ));

  Future<void> archiveGoal(int id) =>
      (_db.update(_db.goals)..where((g) => g.id.equals(id))).write(GoalsCompanion(archivedAt: Value(DateTime.now())));

  Future<void> deleteGoal(int id) async {
    await (_db.delete(_db.goalDeposits)..where((d) => d.goalId.equals(id))).go();
    await (_db.delete(_db.goals)..where((g) => g.id.equals(id))).go();
  }

  /// Puts money towards a goal. [txnId] is set when the user confirmed a real
  /// self-transfer as this deposit, rather than entering it by hand.
  Future<int> deposit({required int goalId, required Paise amount, int? txnId, DateTime? at}) =>
      _db.into(_db.goalDeposits).insert(GoalDepositsCompanion.insert(
            goalId: goalId,
            amountPaise: amount,
            at: at ?? DateTime.now(),
            txnId: Value(txnId),
          ));

  /// Takes money back out of a goal — "use this money". Stored as a negative
  /// deposit so the history keeps both sides, and never guilted in the UI:
  /// Hisplit never moved the money in the first place.
  Future<int> withdraw({required int goalId, required Paise amount}) =>
      deposit(goalId: goalId, amount: -amount);

  Future<void> deleteDeposit(int id) => (_db.delete(_db.goalDeposits)..where((d) => d.id.equals(id))).go();

  // ---- the month ----------------------------------------------------------

  Stream<MonthPlan?> watchMonthPlan(MonthKey month) =>
      (_db.select(_db.monthPlans)..where((p) => p.month.equals(month.id))).watchSingleOrNull();

  Future<void> setExpectedIncome({required MonthKey month, required Paise amount}) =>
      _db.into(_db.monthPlans).insertOnConflictUpdate(MonthPlan(month: month.id, expectedIncomePaise: amount));

  Future<void> closeMonth(MonthKey month) async {
    final existing = await (_db.select(_db.monthPlans)..where((p) => p.month.equals(month.id))).getSingleOrNull();
    await _db.into(_db.monthPlans).insertOnConflictUpdate(MonthPlan(
          month: month.id,
          expectedIncomePaise: existing?.expectedIncomePaise ?? 0,
          closedAt: DateTime.now(),
        ));
  }

  // ---- balances -----------------------------------------------------------

  /// Reads the balance out of every stored message that has one but has not
  /// been read yet.
  ///
  /// Every row keeps its `rawSms`, so the whole history can be filled in one
  /// pass — which is why the forecast is usable on the day this ships rather
  /// than a month later. Safe to call repeatedly: it only touches rows whose
  /// balance is still null.
  Future<int> backfillBalances() async {
    final rows = await (_db.select(_db.transactions)
          ..where((t) => t.balanceAfterPaise.isNull() & t.rawSms.isNotNull()))
        .get();
    final found = <int, Paise>{};
    for (final t in rows) {
      final balance = BalanceParser.read(t.rawSms!);
      if (balance != null) found[t.id] = balance;
    }
    if (found.isEmpty) return 0;
    await _db.batch((b) {
      for (final e in found.entries) {
        b.update(
          _db.transactions,
          TransactionsCompanion(balanceAfterPaise: Value(e.value)),
          where: (t) => t.id.equals(e.key),
        );
      }
    });
    return found.length;
  }
}
