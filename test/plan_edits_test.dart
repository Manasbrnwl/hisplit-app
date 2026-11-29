import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/month.dart';
import 'package:hisplit/data/db/database.dart';
import 'package:hisplit/data/plan_repository.dart';

void main() {
  late AppDatabase db;
  late PlanRepository repo;

  const nov = MonthKey(2026, 11);
  const dec = MonthKey(2026, 12);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = PlanRepository(db);
  });

  tearDown(() => db.close());

  Future<List<EnvelopeRow>> limits(MonthKey m) =>
      (db.select(db.envelopes)..where((e) => e.month.equals(m.id))).get();

  group('a limit on a category never spent on', () {
    test('can be set, and arrives as the user\'s own rather than a proposal', () async {
      await repo.setLimit(month: nov, category: 'health', limit: rupees(2000));
      final rows = await limits(nov);
      expect(rows.single.category, 'health');
      expect(rows.single.limitPaise, rupees(2000));
      expect(rows.single.userSet, isTrue, reason: 'a number the user typed must never be overwritten by a proposal');
    });

    test('setting it twice changes it rather than making a second one', () async {
      await repo.setLimit(month: nov, category: 'health', limit: rupees(2000));
      await repo.setLimit(month: nov, category: 'health', limit: rupees(3500));
      final rows = await limits(nov);
      expect(rows.length, 1);
      expect(rows.single.limitPaise, rupees(3500));
    });

    test('removing it leaves the month without one, not with a zero', () async {
      await repo.setLimit(month: nov, category: 'health', limit: rupees(2000));
      await repo.clearLimit(month: nov, category: 'health');
      expect(await limits(nov), isEmpty, reason: 'a zero limit reads as "spend nothing", which is not what remove means');
    });

    test('a limit on a category the user made themselves works like any other', () async {
      await repo.setLimit(month: nov, category: 'c1795900000000000', limit: rupees(12000));
      expect((await limits(nov)).single.category, 'c1795900000000000');
    });
  });

  group('carrying limits forward', () {
    test('offers only what the user set, never what Hisplit proposed', () async {
      await repo.setLimit(month: nov, category: 'food', limit: rupees(5000));
      await db.into(db.envelopes).insert(EnvelopesCompanion.insert(
            category: 'travel',
            month: nov.id,
            limitPaise: rupees(3000),
          )); // a proposal, not the user's

      expect(await repo.carryForwardCount(dec), 1);
      expect(await repo.carryForward(dec), 1);
      expect((await limits(dec)).map((e) => e.category), ['food']);
    });

    test('says nothing to offer once this month already has them', () async {
      await repo.setLimit(month: nov, category: 'food', limit: rupees(5000));
      await repo.carryForward(dec);
      expect(await repo.carryForwardCount(dec), 0, reason: 'the offer has to disappear once it has been taken');
      expect(await repo.carryForward(dec), 0);
      expect((await limits(dec)).length, 1, reason: 'and taking it twice must not duplicate anything');
    });

    test('never overwrites a limit this month already carries', () async {
      await repo.setLimit(month: nov, category: 'food', limit: rupees(5000));
      await repo.setLimit(month: dec, category: 'food', limit: rupees(9000));
      await repo.carryForward(dec);
      expect((await limits(dec)).single.limitPaise, rupees(9000));
    });

    test('offers nothing when last month was never tuned', () async {
      expect(await repo.carryForwardCount(dec), 0);
    });

    test('the count matches what the copy actually does', () async {
      for (final cat in ['food', 'travel', 'bills']) {
        await repo.setLimit(month: nov, category: cat, limit: rupees(1000));
      }
      final offered = await repo.carryForwardCount(dec);
      expect(await repo.carryForward(dec), offered, reason: 'an offer that copies a different number is a lie');
    });
  });

  group('editing a goal after it exists', () {
    Future<int> aGoal() => repo.addGoal(name: 'Bike', target: rupees(40000), targetDate: DateTime(2027, 3, 31));

    test('the name, the target and the date can all change', () async {
      final id = await aGoal();
      await repo.updateGoal(id: id, name: 'Scooter', target: rupees(65000), targetDate: DateTime(2027, 6, 30));
      final g = await (db.select(db.goals)..where((x) => x.id.equals(id))).getSingle();
      expect(g.name, 'Scooter');
      expect(g.targetPaise, rupees(65000));
      expect(g.targetDate, DateTime(2027, 6, 30));
    });

    test('money already put aside survives the edit', () async {
      final id = await aGoal();
      await repo.deposit(goalId: id, amount: rupees(12000));
      await repo.updateGoal(id: id, target: rupees(20000));

      final deposits = await (db.select(db.goalDeposits)..where((d) => d.goalId.equals(id))).get();
      expect(deposits.single.amountPaise, rupees(12000),
          reason: 'lowering the target means the goal is nearer, never that saved money vanished');
    });

    test('changing one field leaves the others alone', () async {
      final id = await aGoal();
      await repo.updateGoal(id: id, name: 'Bike fund');
      final g = await (db.select(db.goals)..where((x) => x.id.equals(id))).getSingle();
      expect(g.name, 'Bike fund');
      expect(g.targetPaise, rupees(40000));
      expect(g.targetDate, DateTime(2027, 3, 31));
    });
  });

  group('income the user states', () {
    test('is kept for that month and no other', () async {
      await repo.setExpectedIncome(month: nov, amount: rupees(55000));
      final row = await (db.select(db.monthPlans)..where((m) => m.month.equals(nov.id))).getSingle();
      expect(row.expectedIncomePaise, rupees(55000));
      expect(await (db.select(db.monthPlans)..where((m) => m.month.equals(dec.id))).getSingleOrNull(), isNull);
    });

    test('can be restated, and zero hands the month back to the inference', () async {
      await repo.setExpectedIncome(month: nov, amount: rupees(55000));
      await repo.setExpectedIncome(month: nov, amount: rupees(61000));
      await repo.setExpectedIncome(month: nov, amount: 0);
      final row = await (db.select(db.monthPlans)..where((m) => m.month.equals(nov.id))).getSingle();
      expect(row.expectedIncomePaise, 0, reason: 'the plan reads zero as "no stated figure", so inference resumes');
    });
  });
}
