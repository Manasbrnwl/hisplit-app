import 'package:drift/drift.dart';

import '../core/categories.dart';
import 'db/database.dart';

/// Reads and writes the user's categories.
///
/// There is no delete. A category that has been used is part of the history
/// of every transaction that points at it, and removing the row would leave
/// those rows pointing at nothing. Archiving takes it out of every picker
/// while the spends that already carry it keep their name and colour.
class CategoryRepository {
  CategoryRepository(this.db);

  final AppDatabase db;

  Stream<CategorySet> watch() => db.select(db.categories).watch().map(_toSet);

  Future<CategorySet> read() async => _toSet(await db.select(db.categories).get());

  CategorySet _toSet(List<CategoryRow> rows) {
    if (rows.isEmpty) return CategorySet.builtIn; // before the seed lands
    return CategorySet([
      for (final r in rows)
        Category(
          id: r.id,
          name: r.name,
          mark: r.mark,
          swatchId: r.swatchId,
          builtIn: r.builtIn,
          archived: r.archivedAt != null,
          sortOrder: r.sortOrder,
        ),
    ]);
  }

  /// Adds a category and returns it. The new one sorts after everything that
  /// exists, so adding never reshuffles the list the user already knows.
  Future<Category> add({required String name, required String swatchId, String? mark, DateTime? now}) async {
    final at = now ?? DateTime.now();
    final existing = await db.select(db.categories).get();
    final last = existing.fold<int>(-1, (a, r) => r.sortOrder > a ? r.sortOrder : a);
    final cat = Category(
      id: Category.newId(at),
      name: name.trim(),
      mark: (mark?.trim().isNotEmpty ?? false) ? mark!.trim().toUpperCase() : Category.markFor(name),
      swatchId: swatchId,
      sortOrder: last + 1,
    );
    await db.into(db.categories).insert(CategoriesCompanion.insert(
          id: cat.id,
          name: cat.name,
          mark: cat.mark,
          swatchId: cat.swatchId,
          sortOrder: Value(cat.sortOrder),
        ));
    return cat;
  }

  /// Renames and recolours. The id never moves, so every transaction,
  /// envelope and learned merchant that points at this category follows the
  /// change with nothing else to update.
  Future<void> edit(String id, {String? name, String? swatchId, String? mark}) async {
    final clean = name?.trim();
    await (db.update(db.categories)..where((c) => c.id.equals(id))).write(CategoriesCompanion(
      name: clean == null || clean.isEmpty ? const Value.absent() : Value(clean),
      swatchId: swatchId == null ? const Value.absent() : Value(swatchId),
      // A rename re-derives the mark, unless one was given. The mark is two
      // letters of the name; leaving "FD" on a category now called "Khana"
      // would be stale in the one place the user looks most.
      mark: mark != null && mark.trim().isNotEmpty
          ? Value(mark.trim().toUpperCase())
          : (clean == null || clean.isEmpty ? const Value.absent() : Value(Category.markFor(clean))),
    ));
  }

  /// Takes a category out of the pickers. Spends keep it; the plan stops
  /// proposing an envelope for it. [kFallbackCategoryId] can never go.
  Future<void> setArchived(String id, bool archived, {DateTime? now}) async {
    if (id == kFallbackCategoryId && archived) return;
    await (db.update(db.categories)..where((c) => c.id.equals(id)))
        .write(CategoriesCompanion(archivedAt: Value(archived ? (now ?? DateTime.now()) : null)));
  }

  /// Removes a category outright, and only when that is safe.
  ///
  /// Archiving is right for a category with history: those spends point at
  /// it and would be left pointing at nothing. A category added by mistake
  /// has no history, and archiving it would leave it in the archived list
  /// for good, which is clutter rather than care. Returns false — changing
  /// nothing — when the category is built in or anything is filed under it,
  /// so the safe case is the only case.
  Future<bool> deleteIfUnused(String id) async {
    final row = await (db.select(db.categories)..where((c) => c.id.equals(id))).getSingleOrNull();
    if (row == null || row.builtIn) return false;
    if (await usageCount(id) > 0) return false;
    // A limit set on it is this category's own and goes with it; it is a
    // number about a thing that will not exist.
    await (db.delete(db.envelopes)..where((e) => e.category.equals(id))).go();
    await (db.delete(db.categories)..where((c) => c.id.equals(id))).go();
    return true;
  }

  /// How many spends carry this category, so archiving can say what it
  /// affects instead of asking the user to guess.
  Future<int> usageCount(String id) async {
    final q = db.selectOnly(db.transactions)
      ..addColumns([db.transactions.id.count()])
      ..where(db.transactions.category.equals(id));
    final row = await q.getSingle();
    return row.read(db.transactions.id.count()) ?? 0;
  }

  /// How many spends carry each category, for the list to say so on every
  /// row. One grouped query rather than one per category.
  Stream<Map<String, int>> watchUsage() {
    final n = db.transactions.id.count();
    final q = db.selectOnly(db.transactions)
      ..addColumns([db.transactions.category, n])
      ..groupBy([db.transactions.category]);
    return q.watch().map((rows) => {
          for (final r in rows)
            if (r.read(db.transactions.category) case final id?) id: r.read(n) ?? 0,
        });
  }

  Future<void> reorder(List<String> idsInOrder) async {
    await db.batch((b) {
      for (final (i, id) in idsInOrder.indexed) {
        b.update(db.categories, CategoriesCompanion(sortOrder: Value(i)), where: (c) => c.id.equals(id));
      }
    });
  }
}
