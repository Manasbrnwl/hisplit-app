import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/warnings.dart';
import '../../data/shell_providers.dart';
import '../../data/warnings_providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../alerts/alerts_sheet.dart';
import '../bills/bills_screen.dart';
import '../learning/missed_payments_screen.dart';
import '../ledger/ledger_screen.dart';
import '../plan/forecast_screen.dart';
import '../settings/settings_screen.dart';

/// Everything Hisplit has to say, and everything it cannot.
///
/// Both halves belong on one screen. A list of problems without a list of
/// limits invites the user to read silence as "fine", when sometimes it only
/// means the app was never told. Saying what it cannot see is what makes the
/// rest of it worth believing.
class WarningsScreen extends ConsumerWidget {
  const WarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // The inbox scan is too expensive to sit behind every screen, so the
    // warnings provider leaves it out and this screen — the one place the
    // user came to read problems — pays for it.
    final missed = ref.watch(missedCandidatesProvider).value?.length ?? 0;
    final warnings = [
      ...ref.watch(warningsProvider),
      if (missed > 0) Warnings.skipped(missed),
    ];

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 44),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 6),
            child: Text(warnings.isEmpty ? 'Nothing needs you' : 'What needs you', style: t.headlineMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 14),
            child: Text(
              warnings.isEmpty
                  ? 'No limit is over, no bill is close, and everything Hisplit needs is switched on.'
                  : 'Worst first. Nothing here is an emergency on its own — they are the things worth knowing today.',
              style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
            ),
          ),
          for (final (i, w) in warnings.indexed)
            RiseIn(delay: RiseIn.step(i), child: _Card(warning: w)),
          const SizedBox(height: 26),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 6),
            child: Text('What Hisplit cannot tell you', style: t.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 14),
            child: Text(
              'An empty ledger can mean nothing was spent, or that nothing was seen. '
              'These are the cases where it means the second one.',
              style: t.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ),
          for (final l in Limitation.all)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.row)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(l.body, style: t.bodySmall?.copyWith(color: c.textSecondary)),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

class _Card extends ConsumerWidget {
  const _Card({required this.warning});

  final Warning warning;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // Colour is never the only carrier: each level has its own word on the
    // card, so the three are distinguishable without seeing the hue.
    final (tint, ink, word) = switch (warning.level) {
      WarnLevel.urgent => (c.badSoft, c.bad, 'Needs a decision'),
      WarnLevel.notable => (c.warnSoft, c.warn, 'Worth knowing'),
      WarnLevel.setup => (c.surfaceMuted, c.textSecondary, 'Switched off'),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      child: Pressable(
        onTap: () => _go(context, ref, warning.target),
        semanticLabel: '$word: ${warning.title}. ${warning.body}',
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(8)),
              child: Text(word, style: t.bodySmall?.copyWith(color: ink, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 10),
            Text(warning.title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(warning.body, style: t.bodySmall?.copyWith(color: c.textSecondary)),
            if (warning.action case final a?) ...[
              const SizedBox(height: 10),
              Row(children: [
                Text(a, style: t.bodyMedium?.copyWith(color: c.brand, fontWeight: FontWeight.w600)),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 18, color: c.brand),
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  void _go(BuildContext context, WidgetRef ref, WarnTarget target) {
    final nav = Navigator.of(context);
    switch (target) {
      case WarnTarget.bills:
        nav.push(MaterialPageRoute<void>(builder: (_) => const BillsScreen()));
      case WarnTarget.ledger:
        nav.push(MaterialPageRoute<void>(builder: (_) => const LedgerScreen()));
      case WarnTarget.settings:
        nav.push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
      case WarnTarget.teach:
        nav.push(MaterialPageRoute<void>(builder: (_) => const MissedPaymentsScreen()));
      case WarnTarget.forecast:
        nav.push(MaterialPageRoute<void>(builder: (_) => const ForecastScreen()));
      case WarnTarget.alerts:
        showAlertsSheet(context);
      case WarnTarget.plan || WarnTarget.goals:
        // Both live on the Plan tab. Popping alone put the user back on
        // whichever tab they opened this screen from, which was Home, so
        // the button said "Open the plan" and opened nothing.
        ref.read(shellTabProvider.notifier).go(ShellTab.plan);
        nav.pop();
    }
  }
}
