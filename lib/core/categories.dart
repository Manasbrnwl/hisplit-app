import 'package:flutter/material.dart';

/// Spending categories.
///
/// There are two layers here and the difference matters.
///
/// [SpendCategory] is what the SMS parser classifies into. It has to be a
/// fixed set, because the keyword rules are written against these ids and a
/// user renaming "Food & dining" to "Khana" must not stop the parser working.
/// It is also the seed: on first run every one of these becomes a row.
///
/// [Category] is what the user sees and owns. It is a row, so it can be
/// renamed, recoloured, archived, and added to. Its id is what transactions,
/// envelopes and merchant learning store, and a rename never changes the id —
/// which is why everything that refers to a category follows the rename with
/// no migration at all.
enum SpendCategory {
  food('Food & dining', 'FD', Color(0xFFFFE9DC), Color(0xFFB8430F)),
  groceries('Groceries', 'GR', Color(0xFFE2F5DA), Color(0xFF2F7A1F)),
  shopping('Shopping', 'SH', Color(0xFFEDE7FF), Color(0xFF5B3CC4)),
  travel('Travel', 'TR', Color(0xFFDEE8FF), Color(0xFF2448B8)),
  bills('Bills & recharge', 'BL', Color(0xFFDDF3F0), Color(0xFF17716A)),
  entertainment('Entertainment', 'EN', Color(0xFFFFE4EE), Color(0xFFB0285F)),
  health('Health', 'HE', Color(0xFFFFE8E8), Color(0xFFB3261E)),
  people('People', 'PP', Color(0xFFE8E8F7), Color(0xFF3D3D99)),
  other('Other', 'OT', Color(0xFFEFEFF2), Color(0xFF55555F));

  const SpendCategory(this.label, this.mark, this.tint, this.ink);

  final String label;
  final String mark;
  final Color tint; // light background for the logo disc
  final Color ink; // text on that disc (≥4.5:1)

  static SpendCategory fromId(String id) => SpendCategory.values.firstWhere((c) => c.name == id, orElse: () => SpendCategory.other);
}

/// The id every unknown or deleted category falls back to. It is built in and
/// can never be archived, so there is always somewhere for a spend to live.
const kFallbackCategoryId = 'other';

/// One colour a category can wear: a filled disc with a letter mark on it.
///
/// Both colours are fixed rather than theme-dependent, because the disc is a
/// field of its own colour in either theme. What is checked is the pair:
/// [ink] on [tint] clears 4.5:1, and [tint] against both themes' card clears
/// 3:1, so the disc is a shape and the mark is readable. See
/// `test/category_contrast_test.dart`, which measures every swatch.
@immutable
class CategorySwatch {
  const CategorySwatch(this.id, this.name, this.tint, this.ink, this.vivid);

  final String id;

  /// Shown in the colour picker, so it has to be a word, not a hex code.
  final String name;
  final Color tint;
  final Color ink;

  /// The chart colour. The tint is a disc background behind dark letters, so
  /// it is deliberately pale; fourteen pale tints drawn as arcs on a dark
  /// ring are fourteen shades of off-white. This is the same hue with the
  /// chroma it needs to be told apart at a glance, and it clears 3:1 on the
  /// dark page as [ink] does on the light one.
  final Color vivid;

  /// The chart colour for the theme in play: [vivid] on a dark page, [ink]
  /// on a light one. One hue, two renderings, so an arc and its disc below
  /// still read as the same category.
  Color chart(bool dark) => dark ? vivid : ink;

  /// Fourteen, not fifteen: the picker lays out seven to a row at phone
  /// width, so a fifteenth is one orphan on a line of its own. The one
  /// dropped was a second grey close enough to Stone to be a coin toss.
  static const all = <CategorySwatch>[
    CategorySwatch('clay', 'Clay', Color(0xFFFFE9DC), Color(0xFFB8430F), Color(0xFFFF8A4C)),
    CategorySwatch('leaf', 'Leaf', Color(0xFFE2F5DA), Color(0xFF2F7A1F), Color(0xFF5FD35A)),
    CategorySwatch('violet', 'Violet', Color(0xFFEDE7FF), Color(0xFF5B3CC4), Color(0xFFA78BFA)),
    CategorySwatch('sky', 'Sky', Color(0xFFDEE8FF), Color(0xFF2448B8), Color(0xFF6FA8FF)),
    CategorySwatch('teal', 'Teal', Color(0xFFDDF3F0), Color(0xFF17716A), Color(0xFF2DD4BF)),
    CategorySwatch('rose', 'Rose', Color(0xFFFFE4EE), Color(0xFFB0285F), Color(0xFFFF7AA8)),
    CategorySwatch('coral', 'Coral', Color(0xFFFFE8E8), Color(0xFFB3261E), Color(0xFFFF6B6B)),
    CategorySwatch('indigo', 'Indigo', Color(0xFFE8E8F7), Color(0xFF3D3D99), Color(0xFF8A8AFF)),
    CategorySwatch('stone', 'Stone', Color(0xFFEFEFF2), Color(0xFF55555F), Color(0xFFB0B0BC)),
    CategorySwatch('amber', 'Amber', Color(0xFFFFF1CC), Color(0xFF7A4E00), Color(0xFFFFC14D)),
    CategorySwatch('lime', 'Lime', Color(0xFFEDF6CC), Color(0xFF4A6300), Color(0xFFBEE34A)),
    CategorySwatch('plum', 'Plum', Color(0xFFF7E3F5), Color(0xFF7A2A72), Color(0xFFE07AE0)),
    CategorySwatch('cocoa', 'Cocoa', Color(0xFFF1E7DD), Color(0xFF68452A), Color(0xFFC99163)),
    CategorySwatch('ocean', 'Ocean', Color(0xFFD9EEF8), Color(0xFF0D5A77), Color(0xFF4FC3F0)),
  ];

  static CategorySwatch byId(String id) => all.firstWhere((s) => s.id == id, orElse: () => all.last);

  /// The swatch whose colours a seeded built-in already wears, so the nine
  /// seeds and the picker never disagree about what "Clay" looks like.
  static CategorySwatch forColors(Color tint) =>
      all.firstWhere((s) => s.tint.toARGB32() == tint.toARGB32(), orElse: () => all.last);
}

/// A category as the user owns it.
@immutable
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.mark,
    required this.swatchId,
    this.builtIn = false,
    this.archived = false,
    this.sortOrder = 0,
  });

  /// Built from one of the nine seeds, keeping its id, label and colours.
  factory Category.fromSeed(SpendCategory seed, int order) => Category(
        id: seed.name,
        name: seed.label,
        mark: seed.mark,
        swatchId: CategorySwatch.forColors(seed.tint).id,
        builtIn: true,
        sortOrder: order,
      );

  final String id;
  final String name;

  /// Two letters on the disc. Derived from the name unless the user has set
  /// one, which is why it is stored rather than computed at render time: a
  /// rename should not silently change the mark the user chose.
  final String mark;
  final String swatchId;

  /// Seeded, so the parser can still classify into it. A built-in can be
  /// renamed and recoloured like any other; it cannot be archived away
  /// entirely only in the one case of [kFallbackCategoryId].
  final bool builtIn;
  final bool archived;

  /// Kept because the column is, and because the seed writes it. Nothing
  /// reads it for display any more: pickers sort by name. See [CategorySet.byName].
  final int sortOrder;

  CategorySwatch get swatch => CategorySwatch.byId(swatchId);
  Color get tint => swatch.tint;
  Color get ink => swatch.ink;

  /// This category's colour in a chart, for the theme in play.
  Color chart(bool dark) => swatch.chart(dark);

  /// The fallback can never be archived: a spend has to land somewhere.
  bool get canArchive => id != kFallbackCategoryId;

  Category copyWith({String? name, String? mark, String? swatchId, bool? archived, int? sortOrder}) => Category(
        id: id,
        name: name ?? this.name,
        mark: mark ?? this.mark,
        swatchId: swatchId ?? this.swatchId,
        builtIn: builtIn,
        archived: archived ?? this.archived,
        sortOrder: sortOrder ?? this.sortOrder,
      );

  /// "Pets" → "PE", "Home & garden" → "HG", "Dog" → "DO".
  ///
  /// Two initials when there are two words, otherwise the first two letters,
  /// so a mark is always exactly as wide as every other mark on the screen.
  static String markFor(String name) {
    final words = name.split(RegExp(r'[^A-Za-z0-9]+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '??';
    if (words.length == 1) {
      final w = words.first;
      return (w.length == 1 ? '${w[0]}${w[0]}' : w.substring(0, 2)).toUpperCase();
    }
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }

  /// A new category's id: stable, unique, and never colliding with a seed.
  static String newId(DateTime at) => 'c${at.microsecondsSinceEpoch}';
}

/// Every category the user has, in their order, with a lookup that never
/// fails.
///
/// A transaction can hold the id of a category that was archived, or of one
/// that a restored backup does not carry. Neither is an error the user should
/// see: the row still has to draw. [byId] therefore always returns something.
@immutable
class CategorySet {
  const CategorySet(this.all);

  /// What the app shows before the database has answered, and what a fresh
  /// install is seeded from. Never blank, never a spinner over a ledger.
  static final CategorySet builtIn = CategorySet([
    for (final (i, seed) in SpendCategory.values.indexed) Category.fromSeed(seed, i),
  ]);

  final List<Category> all;

  /// What a picker offers: everything not archived, in the user's order.
  /// What a picker offers: everything not archived, A to Z.
  ///
  /// Alphabetical rather than in a stored order, because a user who adds
  /// "Rent" wants to find it where R belongs, not appended after the nine
  /// Hisplit shipped with. "Other" is the exception and always sits last:
  /// it is the bucket, and a bucket in the middle of the list reads as a
  /// category with a strange name.
  List<Category> get active => _ordered(archived: false);

  List<Category> get archived => _ordered(archived: true);

  List<Category> _ordered({required bool archived}) => [
        for (final c in all)
          if (c.archived == archived) c,
      ]..sort(byName);

  /// A to Z, case-insensitive, with the fallback last. Exposed so anything
  /// building its own list of categories sorts them the same way.
  static int byName(Category a, Category b) {
    if (a.id == kFallbackCategoryId) return b.id == kFallbackCategoryId ? 0 : 1;
    if (b.id == kFallbackCategoryId) return -1;
    final byLower = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    // Two categories can share a name only mid-rename; the id keeps the
    // order stable so the list does not flicker while one is being typed.
    return byLower != 0 ? byLower : a.id.compareTo(b.id);
  }

  Category get fallback => byId(kFallbackCategoryId);

  /// Never throws. An id nothing knows about is drawn as itself — titled from
  /// the id — rather than silently becoming "Other", because quietly moving a
  /// spend to another category is worse than showing an unfamiliar name.
  Category byId(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    final seed = SpendCategory.values.where((s) => s.name == id).firstOrNull;
    if (seed != null) return Category.fromSeed(seed, 99);
    if (id == kFallbackCategoryId) return Category.fromSeed(SpendCategory.other, 99);
    return Category(
      id: id,
      name: id.isEmpty ? 'Unknown' : '${id[0].toUpperCase()}${id.substring(1)}',
      mark: Category.markFor(id),
      swatchId: 'stone',
      sortOrder: 99,
    );
  }

  /// True when nothing else already carries this name, ignoring case and the
  /// category being renamed. Two categories with the same name are not an
  /// error the database can catch, but they are one the user would hit.
  bool nameIsFree(String name, {String? except}) {
    final n = name.trim().toLowerCase();
    return !all.any((c) => c.id != except && c.name.trim().toLowerCase() == n);
  }
}
