import 'package:flutter_test/flutter_test.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/features/home/home_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  group('formatInr', () {
    test('uses Indian digit grouping', () {
      expect(formatInr(rupees(120000)), '₹1,20,000');
      expect(formatInr(rupees(2400)), '₹2,400');
    });

    test('signs amounts when asked', () {
      expect(formatInr(-rupees(318), signed: true), '−₹318');
      expect(formatInr(rupees(450), signed: true), '+₹450');
    });
  });

  group('HomeController', () {
    test('starts over budget with the unsplit bill counted in full', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final s = container.read(homeProvider);
      expect(s.spentToday, rupees(2798));
      expect(s.overBudget, isTrue);
    });

    test('splitting equally brings today back under budget', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(homeProvider.notifier).splitPendingEqually();
      final s = container.read(homeProvider);
      expect(s.splitShare, rupees(600));
      expect(s.spentToday, rupees(998));
      expect(s.leftToday, rupees(202));
      expect(s.owedToYou, rupees(320 + 1800));
    });
  });
}
