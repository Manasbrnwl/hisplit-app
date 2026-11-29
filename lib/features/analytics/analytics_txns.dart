import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/analytics.dart';
import '../../core/categories.dart';
import '../../core/money.dart';
import '../../core/pay_type.dart';
import '../../data/analytics_providers.dart';
import '../../data/category_providers.dart';
import '../../data/db/database.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/category_disc.dart';
import '../../widgets/pressable.dart';
import '../ledger/txn_detail_sheet.dart';

/// The payments behind the figure on the Analytics screen.
///
/// It reads the same filter, so the list and the number can never disagree:
/// there is no second query to drift out of step. It says in words what it
/// is showing, because a list of payments with no stated basis is a list
/// nobody can check.
class AnalyticsTxnsScreen extends ConsumerWidget {
  const AnalyticsTxnsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final filter = ref.watch(analyticsFilterProvider);
    final cats = ref.watch(categoriesProvider);
    final rows = ref.watch(analyticsTxnsProvider).value ?? const <Txn>[];
    final counted = [
      for (final x in rows)
        if (x.exclusion == TxnExclusion.none && x.direction == TxnDirection.debit) x,
    ];
    final total = counted.fold<Paise>(0, (a, x) => a + x.effectivePaise);

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 40),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 4),
            child: Text(formatInr(total), style: t.headlineLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 16),
            child: Text(_basis(filter, cats, counted.length), style: t.bodyMedium?.copyWith(color: c.textSecondary)),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
              child: Text('Nothing matches this.', style: t.bodyMedium?.copyWith(color: c.textSecondary)),
            ),
          for (final txn in rows)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
              child: _Row(txn: txn, cats: cats),
            ),
        ],
      ),
    );
  }

  /// What this list is, in one sentence, naming every narrowing that is on.
  static String _basis(AnalyticsFilter f, CategorySet cats, int n) {
    final parts = <String>[
      if (f.category case final x?) 'on ${cats.byId(x).name}',
      if (f.payType case final x?) 'by ${x.label}',
      if (f.account case final x?) 'from ${x.label}',
      if (f.merchant case final x?) 'at $x',
    ];
    final where = parts.isEmpty ? '' : ' ${parts.join(', ')}';
    return '$n ${n == 1 ? 'payment' : 'payments'}$where · ${f.period.label.toLowerCase()}';
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.txn, required this.cats});

  final Txn txn;
  final CategorySet cats;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final excluded = txn.exclusion != TxnExclusion.none;
    final isCredit = txn.direction == TxnDirection.credit;
    final cat = cats.byId(txn.category);
    final amount = formatInr(isCredit ? txn.amountPaise : -txn.effectivePaise, signed: true);

    return Pressable(
      onTap: () => showTxnDetailSheet(context, txn),
      semanticLabel: '${txn.payee}, $amount',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          CategoryDisc(category: cat, excluded: excluded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(txn.payee, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 1),
              Text(
                // Everything this payment is filed under, so a row in a
                // filtered list shows why it is here.
                [
                  DateFormat('d MMM').format(txn.occurredAt),
                  payTypeOf(txn).label,
                  if (!excluded) cat.name,
                  if (txn.mySharePaise != null) 'your share',
                ].join(' · '),
                style: t.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ]),
          ),
          const SizedBox(width: Space.sm),
          Text(
            amount,
            style: t.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: excluded ? c.textTertiary : (isCredit ? c.good : c.text),
            ),
          ),
        ]),
      ),
    );
  }
}
