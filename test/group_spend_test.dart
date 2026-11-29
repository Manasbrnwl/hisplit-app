import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/group_spend.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/core/split_math.dart';
import 'package:hisplit/data/db/database.dart';
import 'package:hisplit/data/splits_repository.dart';

final _now = DateTime(2026, 11, 29, 18);

Split _split(int id, {required int groupId, required int rs, required int mineRs, required DateTime at, int? payer}) => Split(
      id: id,
      groupId: groupId,
      payerPersonId: payer,
      title: 'Bill $id',
      method: SplitMethod.equal,
      totalPaise: rupees(rs),
      mySharePaise: rupees(mineRs),
      createdAt: at,
    );

SplitShare _share(int splitId, int personId, int rs) =>
    SplitShare(splitId: splitId, personId: personId, amountPaise: rupees(rs));

void main() {
  group('the period a group is measured over', () {
    test('last 7 days covers seven whole days, not 168 hours', () {
      // 23 Nov is the seventh day counting back from the 29th inclusive, so
      // a lunch at nine that morning is in, and the 22nd is out.
      expect(GroupPeriod.week.startOn(_now), DateTime(2026, 11, 23));
      expect(GroupPeriod.month.startOn(_now), DateTime(2026, 10, 31));
      expect(GroupPeriod.quarter.startOn(_now), DateTime(2026, 9, 1));
      expect(GroupPeriod.all.startOn(_now), isNull);
    });
  });

  group('what a group has spent', () {
    final splits = [
      _split(1, groupId: 7, rs: 2400, mineRs: 600, at: DateTime(2026, 11, 28)),
      _split(2, groupId: 7, rs: 1000, mineRs: 500, at: DateTime(2026, 11, 23, 9), payer: 2),
      _split(3, groupId: 7, rs: 5000, mineRs: 1250, at: DateTime(2026, 11, 1)),
      _split(4, groupId: 9, rs: 900, mineRs: 450, at: DateTime(2026, 11, 28)),
    ];
    final shares = [
      _share(1, 2, 600), _share(1, 3, 600), _share(1, 4, 600),
      _share(2, 2, 500),
      _share(3, 2, 1250), _share(3, 3, 1250), _share(3, 4, 1250),
      _share(4, 5, 450),
    ];

    GroupSpend run(GroupPeriod p, {int groupId = 7}) =>
        GroupSpend.compute(splits: splits, shares: shares, groupId: groupId, now: _now, period: p);

    test('counts only this group', () {
      expect(run(GroupPeriod.week).total, rupees(3400), reason: 'the other group\'s ₹900 is not ours');
      expect(run(GroupPeriod.week, groupId: 9).total, rupees(900));
    });

    test('only within the period', () {
      expect(run(GroupPeriod.week).count, 2, reason: 'the 1 Nov bill is outside seven days');
      expect(run(GroupPeriod.all).count, 3);
      expect(run(GroupPeriod.all).total, rupees(8400));
    });

    test('a bill exactly on the boundary is in', () {
      // 23 Nov 09:00 is the first morning of the window.
      expect(run(GroupPeriod.week).count, 2);
    });

    test('the whole bill and the user\'s share are both reported', () {
      final s = run(GroupPeriod.week);
      expect(s.total, rupees(3400));
      expect(s.mine, rupees(1100), reason: 'a group total mistaken for a personal one is the whole risk here');
    });

    test('each member\'s share, biggest first, with the user among them', () {
      final s = run(GroupPeriod.week);
      // Person 2: 600 + 500. The user: 600 + 500.
      expect(s.byMember.map((m) => (m.personId, m.amount)), [
        (null, rupees(1100)),
        (2, rupees(1100)),
        (3, rupees(600)),
        (4, rupees(600)),
      ]);
    });

    test('the biggest single bill is named', () {
      expect(run(GroupPeriod.week).largest?.id, 1);
      expect(run(GroupPeriod.all).largest?.id, 3);
    });

    test('a group with nothing in the window is empty, not zero-shaped', () {
      final s = GroupSpend.compute(
        splits: splits,
        shares: shares,
        groupId: 7,
        now: DateTime(2027, 6, 1),
        period: GroupPeriod.week,
      );
      expect(s.isEmpty, isTrue);
      expect(s.byMember, isEmpty);
      expect(s.largest, isNull);
    });

    test('a group that has never been split in is empty', () {
      expect(run(GroupPeriod.all, groupId: 99).isEmpty, isTrue);
    });
  });

  group('editing a group', () {
    late AppDatabase db;
    late SplitsRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = SplitsRepository(db);
    });

    tearDown(() => db.close());

    Future<int> aGroup() async {
      final a = await repo.addPerson(name: 'Asha');
      final b = await repo.addPerson(name: 'Bala');
      return repo.addGroup('Goa Trip', [a, b]);
    }

    Future<List<String>> members(int id) async {
      final gs = await repo.watchGroups().first;
      return gs.firstWhere((g) => g.group.id == id).members.map((m) => m.name).toList()..sort();
    }

    test('a group can be renamed', () async {
      final id = await aGroup();
      await repo.renameGroup(id, '  Goa 2027  ');
      final gs = await repo.watchGroups().first;
      expect(gs.single.group.name, 'Goa 2027', reason: 'and trimmed');
    });

    test('an empty name is refused rather than saved', () async {
      final id = await aGroup();
      await repo.renameGroup(id, '   ');
      expect((await repo.watchGroups().first).single.group.name, 'Goa Trip');
    });

    test('people can be added and removed in one pass', () async {
      final id = await aGroup();
      final c = await repo.addPerson(name: 'Chetan');
      final existing = (await repo.watchGroups().first).single.members;
      final asha = existing.firstWhere((m) => m.name == 'Asha').id;

      await repo.setGroupMembers(id, [asha, c]);
      expect(await members(id), ['Asha', 'Chetan'], reason: 'Bala out, Chetan in');
    });

    test('setting the same members again changes nothing', () async {
      final id = await aGroup();
      final ids = (await repo.watchGroups().first).single.members.map((m) => m.id).toList();
      await repo.setGroupMembers(id, ids);
      expect((await members(id)).length, 2);
    });

    test('removing someone leaves the bills they were part of alone', () async {
      final id = await aGroup();
      final ms = (await repo.watchGroups().first).single.members;
      final asha = ms.firstWhere((m) => m.name == 'Asha').id;
      final bala = ms.firstWhere((m) => m.name == 'Bala').id;

      final split = await repo.createSplit(
        title: 'Dinner',
        total: rupees(900),
        method: SplitMethod.equal,
        result: SplitResult({null: rupees(300), asha: rupees(300), bala: rupees(300)}),
        groupId: id,
      );

      await repo.setGroupMembers(id, [asha]);

      final shares = await db.select(db.splitShares).get();
      expect(shares.where((s) => s.splitId == split).length, 2,
          reason: 'leaving a group is not the same as never having owed');
      expect((await repo.balances())[bala], rupees(300));
    });
  });

  group('removing a group', () {
    late AppDatabase db;
    late SplitsRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = SplitsRepository(db);
    });

    tearDown(() => db.close());

    test('the group goes and its bills stay, with their balances', () async {
      final a = await repo.addPerson(name: 'Asha');
      final id = await repo.addGroup('Goa Trip', [a]);
      final split = await repo.createSplit(
        title: 'Dinner',
        total: rupees(800),
        method: SplitMethod.equal,
        result: SplitResult({null: rupees(400), a: rupees(400)}),
        groupId: id,
      );

      await repo.deleteGroup(id);

      expect(await repo.watchGroups().first, isEmpty);
      final rows = await db.select(db.splits).get();
      expect(rows.single.id, split, reason: 'deleting a trip is not saying the trip never happened');
      expect(rows.single.groupId, isNull);
      expect((await repo.balances())[a], rupees(400));
    });

    test('its membership rows go too, so a new group cannot inherit them', () async {
      final a = await repo.addPerson(name: 'Asha');
      final id = await repo.addGroup('Goa Trip', [a]);
      await repo.deleteGroup(id);
      expect(await db.select(db.groupMembers).get(), isEmpty);
    });
  });
}
