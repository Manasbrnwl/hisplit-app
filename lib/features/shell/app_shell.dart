import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../ledger/add_cash_sheet.dart';
import '../ledger/ledger_screen.dart';
import 'pill_nav_bar.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    // Keeps SMS sync alive for the whole session: drains messages that came in
    // while the app was closed and listens for new ones.
    ref.watch(smsSyncProvider);

    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _index, children: [
        HomeScreen(
          onOpenPeople: () => _go(2),
          onOpenLedger: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LedgerScreen())),
        ),
        const _ComingNext(title: 'Insights', note: 'Monthly donut, category tiles and the "not counted" total land here next.'),
        const _ComingNext(title: 'People', note: 'Balances, friend ledgers, settle up and Gmail reminders land here next.'),
      ]),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: PillNavBar(
          labels: const ['Home', 'Insights', 'People'],
          index: _index,
          onSelect: _go,
          onAdd: () => showAddCashSheet(context),
        ),
      ),
    );
  }
}

class _ComingNext extends StatelessWidget {
  const _ComingNext({required this.title, required this.note});
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 18, Space.screenPad, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: t.headlineMedium),
          const SizedBox(height: Space.md),
          Text(note, style: t.bodyMedium?.copyWith(color: context.colors.textSecondary)),
        ]),
      ),
    );
  }
}
