import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/categories.dart';
import 'category_repository.dart';
import 'providers.dart';

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) => CategoryRepository(ref.watch(databaseProvider)));

final categorySetProvider = StreamProvider<CategorySet>((ref) => ref.watch(categoryRepositoryProvider).watch());

/// The categories, with the built-ins standing in until the database answers.
///
/// Every screen that draws a category reads this one rather than the async
/// value, because a ledger row has to draw on its first frame. The seeds are
/// what the database is about to return in all but the renamed cases, so the
/// stand-in is right rather than merely non-blank.
final categoriesProvider = Provider<CategorySet>(
  (ref) => ref.watch(categorySetProvider).value ?? CategorySet.builtIn,
);

/// How many spends each category holds. The Categories screen shows it on
/// every row: a category is not an abstraction the user should have to open
/// to understand, and "64 spends" is what makes archiving a real decision.
final categoryUsageProvider = StreamProvider<Map<String, int>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchUsage(),
);
