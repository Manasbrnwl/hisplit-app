import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/categories.dart';
import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/plan_providers.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';
import 'add_cash_sheet.dart';
import 'sms_access_card.dart';
import 'txn_detail_sheet.dart';

class LedgerScreen extends ConsumerStatefulWidget {
  const LedgerScreen({super.key});

  @override
  ConsumerState<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends ConsumerState<LedgerScreen> {
  SpendCategory? _filter;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  static DateTime get _thisMonth => DateTime(DateTime.now().year, DateTime.now().month);

  /// How far back the stepper will go. Far enough for any real history,
  /// close enough that it is not an endless walk into empty months.
  static const _monthsBack = 24;

  bool get _atCurrentMonth => !_month.isBefore(_thisMonth);
  bool get _atEarliestMonth =>
      !_month.isAfter(DateTime(_thisMonth.year, _thisMonth.month - _monthsBack));

  void _shiftMonth(int by) => setState(() {
        _month = DateTime(_month.year, _month.month + by);
        // Categories differ month to month, so a filter from the month you
        // just left would silently hide everything in this one.
        _filter = null;
      });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final ledger = ref.watch(monthLedgerProvider(_month));
    final sync = ref.watch(smsSyncProvider);
    final monthName = DateFormat.MMMM().format(_month);
    // Whether this month being empty means "new here" or just "early in the
    // month" — the two need very different words.
    final hasEarlierHistory =
        (ref.watch(planLedgerProvider).value ?? const <Txn>[]).any((x) => x.occurredAt.isBefore(_month));

    return Scaffold(
      body: ledger.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Message(title: 'Couldn\'t load your ledger', body: '$e'),
        data: (all) {
          final summary = _Summary.of(all);
          final categories = {for (final x in all) if (x.exclusion == TxnExclusion.none) SpendCategory.fromId(x.category)}.toList()..sort((a, b) => a.index - b.index);
          final rows = _filter == null ? all : all.where((x) => x.category == _filter!.name).toList();
          final days = _groupByDay(rows);
          final showAccessCard = sync.access == SmsAccess.notGranted || sync.access == SmsAccess.unsupported || sync.importing;

          return CustomScrollView(slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(Space.screenPad, MediaQuery.paddingOf(context).top + 14, Space.screenPad, 0),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  if (Navigator.of(context).canPop()) ...[
                    _CircleButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
                    const SizedBox(width: Space.md),
                  ],
                  Expanded(child: Text('Ledger', style: t.headlineMedium)),
                  _CircleButton(icon: Icons.add_rounded, label: 'Add a cash expense', ink: true, onTap: () => showAddCashSheet(context)),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: _SummaryCard(
                monthName: monthName,
                summary: summary,
                onPrevious: _atEarliestMonth ? null : () => _shiftMonth(-1),
                onNext: _atCurrentMonth ? null : () => _shiftMonth(1),
              ),
            ),
            if (showAccessCard)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
                sliver: SliverToBoxAdapter(child: SmsAccessCard()),
              ),
            if (categories.length > 1)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 64,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(Space.cardInset, 12, Space.cardInset, 4),
                    children: [
                      _FilterChip(label: 'All', selected: _filter == null, onTap: () => setState(() => _filter = null)),
                      for (final cat in categories)
                        _FilterChip(label: cat.label, selected: _filter == cat, onTap: () => setState(() => _filter = _filter == cat ? null : cat)),
                    ],
                  ),
                ),
              ),
            if (all.isEmpty && !showAccessCard)
              SliverToBoxAdapter(
                // The Ledger only ever shows the current month, so on the 1st
                // someone with two years of history lands on an empty screen.
                // "Nothing here yet" would tell them their data is gone.
                child: switch ((_atCurrentMonth, hasEarlierHistory)) {
                  // A past month with nothing in it is a fact, not a prompt.
                  (false, _) => _Message(
                      title: 'Nothing in $monthName',
                      body: 'No payments were recorded that month.',
                    ),
                  // The 1st of the month: the app is not empty, the month is.
                  (true, true) => _Message(
                      title: 'Nothing in $monthName yet',
                      body: 'The month has just started. Step back for earlier months; '
                          'new payments appear here as their SMS arrive.',
                    ),
                  (true, false) => const _Message(
                      title: 'Nothing here yet',
                      body: 'New bank and UPI payments appear here as their SMS arrive. Cash spends can be added with +.',
                    ),
                },
              ),
            for (final day in days) ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.screenPad, 18, Space.screenPad, 8),
                sliver: SliverToBoxAdapter(
                  child: Row(children: [
                    Expanded(child: Text(day.label, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600))),
                    Text(day.spent > 0 ? '${formatInr(day.spent)} spent' : '', style: t.bodySmall),
                  ]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
                sliver: SliverList.separated(
                  itemCount: day.items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                  itemBuilder: (context, i) => _LedgerRow(txn: day.items[i]),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ]);
        },
      ),
      floatingActionButton: kDebugMode && sync.access != SmsAccess.granted
          ? FloatingActionButton.small(
              tooltip: 'Load sample bank SMS (debug only)',
              backgroundColor: c.surface,
              foregroundColor: c.text,
              onPressed: () async {
                final n = await ref.read(smsSyncProvider.notifier).importSamples();
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added $n sample transactions')));
              },
              child: const Icon(Icons.science_outlined),
            )
          : null,
    );
  }
}

@immutable
class _Summary {
  const _Summary({required this.spent, required this.received, required this.notCounted});
  final Paise spent;
  final Paise received;
  final Paise notCounted;

  static _Summary of(List<Txn> rows) {
    var spent = 0, received = 0, notCounted = 0;
    for (final r in rows) {
      if (r.exclusion != TxnExclusion.none) {
        notCounted += r.amountPaise; // card-bill credits and transfers alike
      } else if (r.direction == TxnDirection.debit) {
        spent += r.effectivePaise;
      } else {
        received += r.amountPaise;
      }
    }
    return _Summary(spent: spent, received: received, notCounted: notCounted);
  }
}

@immutable
class _Day {
  const _Day(this.label, this.items, this.spent);
  final String label;
  final List<Txn> items;
  final Paise spent;
}

List<_Day> _groupByDay(List<Txn> rows) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final byDay = <DateTime, List<Txn>>{};
  for (final r in rows) {
    final d = DateTime(r.occurredAt.year, r.occurredAt.month, r.occurredAt.day);
    byDay.putIfAbsent(d, () => []).add(r);
  }
  return [
    for (final e in byDay.entries)
      _Day(
        e.key == today
            ? 'Today'
            : e.key == today.subtract(const Duration(days: 1))
                ? 'Yesterday'
                : DateFormat('EEE, d MMM').format(e.key),
        e.value,
        e.value.where((x) => x.direction == TxnDirection.debit && x.exclusion == TxnExclusion.none).fold(0, (a, x) => a + x.effectivePaise),
      ),
  ];
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.monthName, required this.summary, this.onPrevious, this.onNext});
  final String monthName;
  final _Summary summary;

  /// Null at the ends of the range: the arrow is shown disabled rather than
  /// removed, so the control does not change shape as you step through.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.cardInset, 18, Space.cardInset, 0),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The stepper sits on the figure it changes, so it is obvious which
        // number the arrows move.
        Row(children: [
          Expanded(child: Text('Real spend in $monthName', style: t.bodySmall)),
          _StepButton(icon: Icons.chevron_left_rounded, label: 'Previous month', onTap: onPrevious),
          const SizedBox(width: 4),
          _StepButton(icon: Icons.chevron_right_rounded, label: 'Next month', onTap: onNext),
        ]),
        const SizedBox(height: 4),
        Text(formatInr(summary.spent), style: t.displaySmall),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _Stat(label: 'Money in', value: formatInr(summary.received), color: c.good)),
          Container(width: 1, height: 34, color: c.borderSubtle),
          const SizedBox(width: Space.lg),
          Expanded(child: _Stat(label: 'Not counted', value: formatInr(summary.notCounted), color: c.textSecondary)),
        ]),
        if (summary.notCounted > 0) ...[
          const SizedBox(height: 12),
          Text('Self-transfers and card-bill payments are set aside so nothing is counted twice.', style: t.bodySmall),
        ],
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: t.bodySmall),
      const SizedBox(height: 2),
      Text(value, style: t.bodyLarge?.copyWith(color: color, fontSize: 17, fontFeatures: const [FontFeature.tabularFigures()])),
    ]);
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.txn});
  final Txn txn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cat = SpendCategory.fromId(txn.category);
    final excluded = txn.exclusion != TxnExclusion.none;
    final isCredit = txn.direction == TxnDirection.credit;
    final source = txn.source == TxnSource.manual ? 'Cash' : [if (txn.bank != null) txn.bank!, if (txn.accountMask != null) '••${txn.accountMask}'].join(' ');
    final label = txn.exclusion == TxnExclusion.repayment
        ? 'Repayment'
        : txn.mySharePaise != null
            ? 'Your share of ${formatInr(txn.amountPaise)}'
            : (excluded ? '' : cat.label);
    final subtitle = [source, DateFormat.jm().format(txn.occurredAt), label].where((s) => s.isNotEmpty).join(' · ');
    final amount = formatInr(isCredit ? txn.amountPaise : -txn.effectivePaise, signed: true);

    return Pressable(
      onTap: () => showTxnDetailSheet(context, txn),
      semanticLabel: '${txn.payee}, $amount${excluded ? ', not counted' : ''}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: excluded ? c.surfaceMuted : cat.tint, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: excluded
                ? Icon(Icons.swap_horiz_rounded, size: 19, color: c.textSecondary)
                : Text(cat == SpendCategory.people ? _initials(txn.payee) : cat.mark, style: TextStyle(color: cat.ink, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(txn.payee, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 1),
              Text(subtitle, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: Space.sm),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              amount,
              style: t.bodyLarge?.copyWith(
                color: excluded ? c.textSecondary : (isCredit ? c.good : c.text),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (excluded) ...[
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(6)),
                child: Text('Not counted', style: t.bodySmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w600)),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// "Nisha Kapoor" → "NK"; people get their initials, merchants a category mark.
String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(right: Space.sm),
      child: Semantics(
        selected: selected,
        child: Pressable(
          onTap: onTap,
          semanticLabel: 'Filter: $label',
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? c.ink : c.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(label, style: TextStyle(color: selected ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.label, required this.onTap, this.ink = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool ink;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: ink ? c.ink : c.surface, shape: BoxShape.circle),
        child: Icon(icon, color: ink ? c.onInk : c.text, size: 22),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 40, Space.screenPad, 0),
      child: Column(children: [
        Text(title, style: t.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(body, style: t.bodySmall, textAlign: TextAlign.center),
      ]),
    );
  }
}

/// A month arrow. Disabled rather than hidden at the ends of the range, and
/// a 44dp target even though the glyph is small.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: c.surfaceMuted, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: enabled ? c.text : c.textTertiary),
          ),
        ),
      ),
    );
  }
}
