import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/today.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../ledger/add_cash_sheet.dart';
import '../ledger/ledger_screen.dart';
import '../../core/money.dart';
import '../../data/splits_repository.dart';
import '../payment_popup/live_payment_sheet.dart';
import '../people/people_screen.dart';
import '../split/split_screen.dart';
import 'pill_nav_bar.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  int _index = 0;
  StreamSubscription<Txn>? _newDebits;
  StreamSubscription<AutoSettlement>? _autoSettled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Live debits while the app is open get the in-app popup.
    _newDebits = ref.read(smsSyncProvider.notifier).newDebits.listen(_onNewDebit);
    _autoSettled = ref.read(smsSyncProvider.notifier).autoSettled.listen((m) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${m.person.name.split(' ').first} paid you back ${formatInr(m.amount)}. Their balance is updated.'),
      ));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleLaunchAction());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _newDebits?.cancel();
    _autoSettled?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Back from Settings (overlay permission) or from the popup / a notification.
    ref.invalidate(alertPermissionsProvider);
    ref.invalidate(todayLedgerProvider); // rolls the day over after midnight
    ref.read(smsSyncProvider.notifier).drain().then((_) => _handleLaunchAction());
  }

  Future<void> _handleLaunchAction() async {
    final action = await ref.read(alertsChannelProvider).takeLaunchAction();
    if (action == null || action.action != 'split' || !mounted) return;
    final sync = ref.read(smsSyncProvider.notifier);
    await sync.drain();
    final txn = await ref.read(ledgerRepositoryProvider).findBySms(action.sender, action.at);
    if (txn == null || !mounted) return;
    await ref.read(ledgerRepositoryProvider).setSplitState(txn.id, SplitState.pending);
    setState(() => _index = 0);
    if (mounted) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SplitScreen(txn: txn)));
  }

  void _onNewDebit(Txn txn) {
    // In the background the native overlay already showed this payment; the
    // engine still receives the SMS, so don't queue a second, in-app popup.
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final settings = ref.read(settingsProvider).value;
    if (!mounted || settings == null || !settings.popupsEnabled || txn.amountPaise < settings.popupMinimum) return;
    showLivePaymentSheet(context, txn);
  }

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    // Keeps SMS sync alive for the whole session.
    ref.watch(smsSyncProvider);

    // The native popup and nudges run while the app is closed, so hand them
    // today's ledger-accurate spend and the settings whenever either changes.
    ref.listen<AsyncValue<TodaySummary>>(todaySummaryProvider, (_, next) {
      final summary = next.value;
      final settings = ref.read(settingsProvider).value;
      if (summary != null && settings != null) {
        ref.read(alertsChannelProvider).syncBudget(settings: settings, spentToday: summary.spent);
      }
    });

    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _index, children: [
        HomeScreen(
          onOpenLedger: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LedgerScreen())),
          onOpenPeople: () => _go(2),
        ),
        const _ComingNext(title: 'Insights', note: 'Monthly donut, category tiles and the "not counted" total land here next.'),
        const PeopleScreen(),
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
