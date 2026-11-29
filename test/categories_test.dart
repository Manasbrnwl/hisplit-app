import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/categories.dart';
import 'package:hisplit/theme/tokens.dart';

/// WCAG relative luminance.
double _lum(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('every swatch is readable in both themes', () {
    test('the mark on its disc clears 4.5:1', () {
      for (final s in CategorySwatch.all) {
        expect(
          _contrast(s.ink, s.tint),
          greaterThanOrEqualTo(4.5),
          reason: '${s.name}: the two letters on the disc are the only thing on it',
        );
      }
    });

    test('the disc reads against the card in both themes, one way or the other', () {
      // In light mode a pastel disc on a near-white card is barely a shape
      // (about 1.2:1) and never was one: what you see there are the two
      // letters, which are dark. In dark mode it is the other way round —
      // the disc is a bright field and the dark mark reads against it, not
      // against the card. Either is fine; neither is not. The colour is
      // never the only carrier of which category this is, because the name
      // is always written beside the disc.
      for (final s in CategorySwatch.all) {
        for (final (theme, card) in [('light', HisplitColors.light.surface), ('dark', HisplitColors.dark.surface)]) {
          final discShows = _contrast(s.tint, card) >= 3.0;
          final markShows = _contrast(s.ink, card) >= 4.5;
          expect(
            discShows || markShows,
            isTrue,
            reason: '${s.name} on the $theme card: neither the disc nor its letters would be visible',
          );
        }
      }
    });

    test('no two swatches are the same colour', () {
      final seen = <int>{};
      for (final s in CategorySwatch.all) {
        expect(seen.add(s.tint.toARGB32()), isTrue, reason: '${s.name} repeats a colour already offered');
      }
    });

    test('every built-in seed wears a swatch from the picker', () {
      for (final c in CategorySet.builtIn.all) {
        expect(
          CategorySwatch.all.any((s) => s.id == c.swatchId),
          isTrue,
          reason: '${c.name} would show a colour the user cannot choose',
        );
      }
    });
  });

  group('the seeds', () {
    test('every parser category exists as a row', () {
      for (final seed in SpendCategory.values) {
        final c = CategorySet.builtIn.byId(seed.name);
        expect(c.id, seed.name);
        expect(c.name, seed.label);
        expect(c.builtIn, isTrue, reason: 'the parser classifies into it, so it has to be there');
      }
    });

    test('"Other" can never be archived', () {
      expect(CategorySet.builtIn.byId(kFallbackCategoryId).canArchive, isFalse);
      expect(CategorySet.builtIn.byId('food').canArchive, isTrue);
    });
  });

  group('a lookup never fails', () {
    test('an id nothing knows about is shown as itself, not quietly moved', () {
      final set = CategorySet.builtIn;
      final unknown = set.byId('rent');
      expect(unknown.id, 'rent', reason: 'moving a spend to Other behind the user\'s back loses their answer');
      expect(unknown.name, 'Rent');
      expect(unknown.mark, 'RE');
    });

    test('an empty id still draws', () {
      expect(CategorySet.builtIn.byId('').name, 'Unknown');
    });
  });

  group('renaming', () {
    test('keeps the id, which is what every spend and envelope points at', () {
      final before = CategorySet.builtIn.byId('food');
      final after = before.copyWith(name: 'Khana');
      expect(after.id, before.id);
      expect(after.name, 'Khana');
      expect(after.builtIn, isTrue, reason: 'a renamed built-in is still what the parser files into');
    });

    test('a name already taken is caught before it is saved', () {
      final set = CategorySet.builtIn;
      expect(set.nameIsFree('Groceries'), isFalse);
      expect(set.nameIsFree('groceries  '), isFalse, reason: 'case and padding are not a different name');
      expect(set.nameIsFree('Rent'), isTrue);
      expect(set.nameIsFree('Groceries', except: 'groceries'), isTrue, reason: 'renaming a thing to its own name is allowed');
    });
  });

  group('marks', () {
    test('two words give two initials, one word gives two letters', () {
      expect(Category.markFor('Pets'), 'PE');
      expect(Category.markFor('Home & garden'), 'HG');
      expect(Category.markFor('Food & dining'), 'FD');
      expect(Category.markFor('a'), 'AA', reason: 'one letter still has to fill the disc');
      expect(Category.markFor('  '), '??');
    });
  });

  group('the active list', () {
    test('archived categories leave the pickers', () {
      final set = CategorySet([
        const Category(id: 'a', name: 'Alpha', mark: 'AL', swatchId: 'clay'),
        const Category(id: 'b', name: 'Beta', mark: 'BE', swatchId: 'leaf', archived: true),
        const Category(id: 'c', name: 'Gamma', mark: 'GA', swatchId: 'sky'),
      ]);
      expect(set.active.map((c) => c.id), ['a', 'c']);
      expect(set.archived.map((c) => c.id), ['b']);
    });
  });

  group('the order a picker shows', () {
    test('A to Z, whatever order the rows came back in', () {
      final set = CategorySet([
        const Category(id: 'c', name: 'Zebra', mark: 'ZE', swatchId: 'sky', sortOrder: 0),
        const Category(id: 'a', name: 'Apples', mark: 'AP', swatchId: 'clay', sortOrder: 9),
        const Category(id: 'b', name: 'Mangoes', mark: 'MA', swatchId: 'leaf', sortOrder: 4),
      ]);
      expect(set.active.map((c) => c.name), ['Apples', 'Mangoes', 'Zebra']);
    });

    test('a category the user adds lands where its letter belongs', () {
      final set = CategorySet([
        ...CategorySet.builtIn.all,
        const Category(id: 'c1', name: 'Rent', mark: 'RE', swatchId: 'amber', sortOrder: 99),
      ]);
      expect(set.active.map((c) => c.name), [
        'Bills & recharge',
        'Entertainment',
        'Food & dining',
        'Groceries',
        'Health',
        'People',
        'Rent',
        'Shopping',
        'Travel',
        'Other',
      ]);
    });

    test('"Other" is last even though O is not', () {
      expect(CategorySet.builtIn.active.last.id, kFallbackCategoryId);
      final set = CategorySet([
        ...CategorySet.builtIn.all,
        const Category(id: 'c1', name: 'Zebra', mark: 'ZE', swatchId: 'amber'),
      ]);
      expect(set.active.last.id, kFallbackCategoryId, reason: 'the bucket goes under the list, not into it');
      expect(set.active[set.active.length - 2].name, 'Zebra');
    });

    test('case does not make its own section', () {
      final set = CategorySet([
        const Category(id: 'a', name: 'apples', mark: 'AP', swatchId: 'clay'),
        const Category(id: 'b', name: 'Bananas', mark: 'BA', swatchId: 'leaf'),
        const Category(id: 'c', name: 'Cherries', mark: 'CH', swatchId: 'sky'),
      ]);
      expect(set.active.map((c) => c.name), ['apples', 'Bananas', 'Cherries']);
    });

    test('archived categories are sorted the same way', () {
      final set = CategorySet([
        const Category(id: 'a', name: 'Zebra', mark: 'ZE', swatchId: 'clay', archived: true),
        const Category(id: 'b', name: 'Apples', mark: 'AP', swatchId: 'leaf', archived: true),
      ]);
      expect(set.archived.map((c) => c.name), ['Apples', 'Zebra']);
    });

    test('two rows sharing a name keep a stable order rather than flickering', () {
      final set = CategorySet([
        const Category(id: 'b', name: 'Food', mark: 'FO', swatchId: 'clay'),
        const Category(id: 'a', name: 'Food', mark: 'FO', swatchId: 'leaf'),
      ]);
      expect(set.active.map((c) => c.id), ['a', 'b']);
    });
  });

  test('a new id never collides with a built-in one', () {
    final id = Category.newId(DateTime(2026, 11, 29));
    expect(SpendCategory.values.any((s) => s.name == id), isFalse);
    expect(id.startsWith('c'), isTrue);
  });
}
