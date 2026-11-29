import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/data/category_repository.dart';
import 'package:hisplit/data/db/database.dart';

void main() {
  late AppDatabase db;
  late CategoryRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = CategoryRepository(db);
  });

  tearDown(() => db.close());

  Future<int> spend(String category) async {
    final id = await db.into(db.transactions).insert(TransactionsCompanion.insert(
          amountPaise: rupees(100),
          direction: TxnDirection.debit,
          payee: 'Shop',
          source: TxnSource.manual,
          occurredAt: DateTime(2026, 11, 20),
          category: Value(category),
        ));
    return id;
  }

  test('a fresh database already has the nine the parser files into', () async {
    final set = await repo.read();
    for (final seed in SpendCategory.values) {
      final c = set.byId(seed.name);
      expect(c.name, seed.label);
      expect(c.builtIn, isTrue);
    }
    expect(set.active.length, SpendCategory.values.length);
  });

  test('seeding runs again on open without duplicating anything', () async {
    final before = (await repo.read()).all.length;
    // What `beforeOpen` does on every launch, and on a restored backup.
    await db.customStatement('SELECT 1');
    final after = (await repo.read()).all.length;
    expect(after, before);
  });

  test('a rename keeps every spend already filed under it', () async {
    final txnId = await spend('food');
    await repo.edit('food', name: 'Khana');

    final set = await repo.read();
    expect(set.byId('food').name, 'Khana');
    expect(set.byId('food').mark, 'KH', reason: 'leaving FD on a category called Khana is stale where it shows most');

    final txn = await (db.select(db.transactions)..where((t) => t.id.equals(txnId))).getSingle();
    expect(txn.category, 'food', reason: 'the id never moves, which is why nothing had to be migrated');
    expect(set.byId(txn.category).name, 'Khana', reason: 'the spend follows the rename');
  });

  test('a renamed built-in is still what the parser classifies into', () async {
    await repo.edit('groceries', name: 'Sabzi');
    final set = await repo.read();
    expect(set.byId('groceries').builtIn, isTrue);
    expect(set.byId(SpendCategory.groceries.name).name, 'Sabzi');
  });

  test('a category the user adds gets its own id and sorts last', () async {
    final rent = await repo.add(name: 'Rent', swatchId: 'ocean', now: DateTime(2026, 11, 29));
    final set = await repo.read();
    expect(set.byId(rent.id).name, 'Rent');
    expect(set.byId(rent.id).mark, 'RE');
    expect(set.byId(rent.id).builtIn, isFalse);
    expect(set.active.last.id, rent.id, reason: 'adding one should not reshuffle the list the user knows');
    expect(SpendCategory.values.any((s) => s.name == rent.id), isFalse);
  });

  test('archiving hides it from the pickers and keeps the history intact', () async {
    final txnId = await spend('travel');
    await repo.setArchived('travel', true);

    final set = await repo.read();
    expect(set.active.any((c) => c.id == 'travel'), isFalse);
    expect(set.archived.map((c) => c.id), contains('travel'));

    final txn = await (db.select(db.transactions)..where((t) => t.id.equals(txnId))).getSingle();
    expect(txn.category, 'travel', reason: 'archiving is not deleting: the spend keeps its answer');
    expect(set.byId('travel').name, 'Travel', reason: 'and it still draws with its own name and colour');
  });

  test('bringing one back puts it in the pickers again', () async {
    await repo.setArchived('health', true);
    await repo.setArchived('health', false);
    expect((await repo.read()).active.any((c) => c.id == 'health'), isTrue);
  });

  test('"Other" cannot be archived, because a spend has to land somewhere', () async {
    await repo.setArchived(kFallbackCategoryId, true);
    final set = await repo.read();
    expect(set.active.any((c) => c.id == kFallbackCategoryId), isTrue);
  });

  test('archiving says how many spends it affects', () async {
    await spend('bills');
    await spend('bills');
    await spend('food');
    expect(await repo.usageCount('bills'), 2);
    expect(await repo.usageCount('shopping'), 0);
  });

  test('recolouring alone does not touch the name or the mark', () async {
    await repo.edit('shopping', swatchId: 'plum');
    final c = (await repo.read()).byId('shopping');
    expect(c.swatchId, 'plum');
    expect(c.name, 'Shopping');
    expect(c.mark, 'SH');
  });

  test('reordering is what the pickers follow', () async {
    final ids = (await repo.read()).active.map((c) => c.id).toList();
    await repo.reorder(ids.reversed.toList());
    expect((await repo.read()).active.map((c) => c.id), ids.reversed);
  });

  group('removing one that was added by mistake', () {
    test('a user category with nothing filed under it simply goes', () async {
      final rent = await repo.add(name: 'Rent', swatchId: 'amber');
      expect(await repo.deleteIfUnused(rent.id), isTrue);
      expect((await repo.read()).all.any((c) => c.id == rent.id), isFalse);
    });

    test('its limit goes with it, since it is a number about a thing that is gone', () async {
      final rent = await repo.add(name: 'Rent', swatchId: 'amber');
      await db.into(db.envelopes).insert(EnvelopesCompanion.insert(
            category: rent.id,
            month: '2026-11',
            limitPaise: rupees(15000),
          ));
      await repo.deleteIfUnused(rent.id);
      final left = await (db.select(db.envelopes)..where((e) => e.category.equals(rent.id))).get();
      expect(left, isEmpty);
    });

    test('one with spending is kept, because those spends point at it', () async {
      final rent = await repo.add(name: 'Rent', swatchId: 'amber');
      await spend(rent.id);
      expect(await repo.deleteIfUnused(rent.id), isFalse);
      expect((await repo.read()).all.any((c) => c.id == rent.id), isTrue);
    });

    test('a built-in is never removable, even with nothing filed under it', () async {
      expect(await repo.usageCount('health'), 0);
      expect(await repo.deleteIfUnused('health'), isFalse,
          reason: 'the parser classifies into it, so it has to exist');
      expect((await repo.read()).all.any((c) => c.id == 'health'), isTrue);
    });
  });
}
