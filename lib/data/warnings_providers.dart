import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/goals.dart';
import '../core/warnings.dart';
import 'backup_controller.dart';
import 'db/database.dart';
import 'category_providers.dart';
import 'plan_providers.dart';
import 'providers.dart';

/// Everything that is currently wrong, worst first.
///
/// Composed from the screens' own data rather than from a second source, so
/// a warning can never claim something the screen behind it disagrees with.
/// It deliberately does not read the missed-message count: that one needs a
/// scan of the inbox, which is too expensive to run behind every screen, so
/// the warnings screen asks for it on its own.
final warningsProvider = Provider<List<Warning>>((ref) {
  final summary = ref.watch(planSummaryProvider).value;
  final envelopes = ref.watch(envelopePlanProvider).value;
  final goals = ref.watch(goalsProvider).value;
  final backup = ref.watch(backupControllerProvider).schedule;
  final sync = ref.watch(smsSyncProvider);
  final perms = ref.watch(alertPermissionsProvider).value;
  final bills = ref.watch(billsProvider).value ?? const [];

  final now = DateTime.now();
  final soon = now.add(const Duration(days: Warnings.billSoonDays));
  var dueSoon = 0, dueSoonCount = 0;
  for (final b in bills) {
    if (b.status != BillStatus.due || b.dueDate.isAfter(soon)) continue;
    dueSoon += b.minDuePaise ?? b.amountPaise;
    dueSoonCount++;
  }

  return Warnings.compose(
    summary: summary,
    envelopes: envelopes,
    goals: goals ?? const GoalsSummary(goals: []),
    categories: ref.watch(categoriesProvider),
    backup: backup,
    smsGranted: sync.access == SmsAccess.granted,
    popupBlocked: perms?.overlayBlocked ?? false,
    // Counted by the warnings screen, which can afford the inbox scan.
    skippedMessages: 0,
    billsDueSoon: dueSoon,
    billsDueSoonCount: dueSoonCount,
  );
});
