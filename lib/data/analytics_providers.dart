import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics.dart';
import 'db/database.dart';
import 'providers.dart';

/// The filter the Analytics screen is currently showing.
///
/// It lives in a provider rather than in the screen's state so that tapping
/// through from elsewhere — a category on the Plan screen, an account on
/// Insights — can open Analytics already narrowed.
class AnalyticsFilterNotifier extends Notifier<AnalyticsFilter> {
  @override
  AnalyticsFilter build() => const AnalyticsFilter();

  void set(AnalyticsFilter f) => state = f;
  void update(AnalyticsFilter Function(AnalyticsFilter) f) => state = f(state);
  void clear() => state = AnalyticsFilter(period: state.period);
}

final analyticsFilterProvider =
    NotifierProvider<AnalyticsFilterNotifier, AnalyticsFilter>(AnalyticsFilterNotifier.new);

/// Every payment, for any period the user picks.
///
/// Analytics offers "Everything", so it cannot read a windowed slice: it
/// reads the lot and filters in memory. A personal ledger is thousands of
/// rows, not millions, and one stream the whole screen shares beats five
/// queries that can disagree with each other.
final analyticsLedgerProvider = StreamProvider<List<Txn>>(
  (ref) => ref.watch(ledgerRepositoryProvider).watchRange(DateTime(2000), DateTime(2100)),
);

final analyticsResultProvider = Provider<AsyncValue<AnalyticsResult>>((ref) {
  final filter = ref.watch(analyticsFilterProvider);
  return ref.watch(analyticsLedgerProvider).whenData(
        (rows) => AnalyticsResult.compute(rows, filter: filter, now: DateTime.now()),
      );
});

/// The payments behind whatever is on screen, newest first. This is what
/// makes every breakdown tappable: the number and the rows behind it come
/// from the same filter, so they can never disagree.
final analyticsTxnsProvider = Provider<AsyncValue<List<Txn>>>((ref) {
  final filter = ref.watch(analyticsFilterProvider);
  final now = DateTime.now();
  return ref.watch(analyticsLedgerProvider).whenData((rows) {
    final out = [
      for (final t in rows)
        if (filter.admits(t, now: now)) t,
    ];
    out.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return out;
  });
});
