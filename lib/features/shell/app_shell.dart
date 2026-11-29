import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/categories.dart';
import '../../core/envelopes.dart';
import '../../core/goals.dart';
import '../../core/month_wrap.dart';
import '../../core/today.dart';
import '../../data/db/database.dart';
import '../../data/category_providers.dart';
import '../../data/plan_providers.dart';
import '../../data/shell_providers.dart';
import '../../sms/sms_parser.dart';
import '../../data/providers.dart';
import '../../data/backup_controller.dart';
import '../home/home_screen.dart';
import '../insights/insights_screen.dart';
import '../ledger/add_cash_sheet.dart';
import '../ledger/ledger_screen.dart';
import '../../core/money.dart';
import '../../data/splits_repository.dart';
import '../payment_popup/live_payment_sheet.dart';
import '../people/people_screen.dart';
import '../permissions/permissions_gate.dart';
import '../plan/plan_screen.dart';
import '../split/split_screen.dart';
import 'pill_nav_bar.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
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
    // Everything Hisplit asks for, asked once, on open. Never blocking.
    WidgetsBinding.instance.addPostFrameCallback((_) => _askForWhatIsMissing());
    // Reads the balance out of every stored message that has one. Every row
    // keeps its rawSms, so the whole history fills in one pass and the plan
    // is accurate immediately rather than a month from now. Cheap to repeat:
    // it only touches rows whose balance is still unread.
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(planRepositoryProvider).backfillBalances());
    // Hand native the categories so the popup's picker can open on the right
    // one. Dart stays the only place categorisation is defined.
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(alertsChannelProvider).syncCategories(
          labels: {for (final c in SpendCategory.values) c.name: c.label},
          keywords: SmsParser.keywords,
        ));
    // Daily Drive backup, only once the user has backed up by hand.
    Future.delayed(const Duration(seconds: 3), () => ref.read(backupControllerProvider.notifier).autoBackUpIfDue());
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

  bool _askedThisLaunch = false;

  /// Shown once per launch, and only when something is actually missing.
  Future<void> _askForWhatIsMissing() async {
    if (_askedThisLaunch || !mounted) return;
    _askedThisLaunch = true;
    // Let the first frame settle, and let the permission read come back,
    // so the sheet never opens on a stale answer.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final perms = await ref.read(alertPermissionsProvider.future);
    final access = ref.read(smsSyncProvider).access;
    final missing = access == SmsAccess.notGranted || !perms.all || perms.overlayBlocked || !perms.batteryUnrestricted;
    if (!missing || !mounted) return;
    // A payment the popup is asking about comes first; this can wait.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await showPermissionsGate(context);
  }

  Future<void> _handleLaunchAction() async {
    final action = await ref.read(alertsChannelProvider).takeLaunchAction();
    if (action == null || action.action != 'split' || !mounted) return;
    final sync = ref.read(smsSyncProvider.notifier);
    await sync.drain();
    final txn = await ref.read(ledgerRepositoryProvider).findBySms(action.sender, action.at);
    if (txn == null || !mounted) return;
    await ref.read(ledgerRepositoryProvider).setSplitState(txn.id, SplitState.pending);
    ref.read(shellTabProvider.notifier).go(ShellTab.home);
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

  void _go(int i) => ref.read(shellTabProvider.notifier).go(i);

  @override
  Widget build(BuildContext context) {
    // Keeps SMS sync alive for the whole session.
    ref.watch(smsSyncProvider);
    final index = ref.watch(shellTabProvider);

    // The native popup and nudges run while the app is closed, so hand them
    // today's ledger-accurate spend and the settings whenever either changes.
    // Park the month-end wrap with native whenever the plan moves, so the
    // notification on the 1st has something true to say even though the app
    // will not be open.
    ref.listen<AsyncValue<EnvelopePlan>>(envelopePlanProvider, (_, next) {
      final envelopes = next.value;
      final summary = ref.read(planSummaryProvider).value;
      if (envelopes == null || summary == null) return;
      final wrap = MonthWrap.compose(
        month: envelopes.month,
        envelopes: envelopes,
        goals: ref.read(goalsProvider).value ?? const GoalsSummary(goals: []),
        spent: summary.spentThisMonth,
        categories: ref.read(categoriesProvider),
      );
      ref.read(alertsChannelProvider).syncMonthWrap(month: wrap.month.id, title: wrap.title, body: wrap.body);
    });

    ref.listen<AsyncValue<TodaySummary>>(todaySummaryProvider, (_, next) {
      final summary = next.value;
      final settings = ref.read(settingsProvider).value;
      if (summary != null && settings != null) {
        ref.read(alertsChannelProvider).syncBudget(settings: settings, spentToday: summary.spent);
      }
    });

    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: index, children: [
        HomeScreen(
          onOpenLedger: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LedgerScreen())),
          onOpenPeople: () => _go(3),
          onOpenPlan: () => _go(1),
        ),
        const PlanScreen(),
        const InsightsScreen(),
        const PeopleScreen(),
      ]),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: PillNavBar(
          labels: const ['Home', 'Plan', 'Insights', 'People'],
          index: index,
          onSelect: _go,
          onAdd: () => showAddCashSheet(context),
        ),
      ),
    );
  }
}
