import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics.dart';
import '../../core/categories.dart';
import '../../core/money.dart';
import '../../core/pay_type.dart';
import '../../data/analytics_providers.dart';
import '../../data/category_providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/category_disc.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import 'analytics_txns.dart';

/// Where the money went, from four angles at once.
///
/// Insights answers "how am I doing" in one glance. This answers the
/// follow-up — which category, which card, which shop, which day — and it
/// answers it with the payments still attached: every line here opens the
/// rows behind it, so no figure on this screen has to be taken on trust.
class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final filter = ref.watch(analyticsFilterProvider);
    final result = ref.watch(analyticsResultProvider);
    final cats = ref.watch(categoriesProvider);

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 48),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
            child: Row(children: [
              CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 14),
            child: Text('Analytics', style: t.headlineMedium),
          ),
          const _PeriodStrip(),
          const _ActiveFilters(),
          switch (result) {
            AsyncValue(hasError: true, :final error?) => Padding(
                padding: const EdgeInsets.all(Space.screenPad),
                child: Text("Couldn't read your ledger: $error", style: t.bodyMedium),
              ),
            AsyncValue(hasValue: true, :final value?) when !value.isEmpty => _Body(result: value, filter: filter, cats: cats),
            AsyncValue(hasValue: true) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
                child: Text(
                  filter.isWide
                      ? 'No payments in this stretch. Try a longer one.'
                      : 'Nothing matches all of these filters together. Drop one to widen it.',
                  style: t.bodyMedium?.copyWith(color: c.textSecondary),
                ),
              ),
            _ => const Padding(
                padding: EdgeInsets.symmetric(vertical: 80),
                child: Center(child: CircularProgressIndicator()),
              ),
          },
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.result, required this.filter, required this.cats});

  final AnalyticsResult result;
  final AnalyticsFilter filter;
  final CategorySet cats;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      RiseIn(child: _Headline(result: result)),
      RiseIn(delay: RiseIn.step(1), child: _Section(title: 'By category', children: [
        for (final b in result.byCategory)
          _Line(
            label: cats.byId(b.key).name,
            color: cats.byId(b.key).chart(Theme.of(context).brightness == Brightness.dark),
            leading: CategoryDisc(category: cats.byId(b.key), size: 34),
            amount: b.amount,
            count: b.count,
            percent: result.percentOf(b.amount),
            selected: filter.category == b.key,
            onTap: (ref) => ref.read(analyticsFilterProvider.notifier).update(
                  (f) => f.category == b.key ? f.copyWith(clearCategory: true) : f.copyWith(category: b.key),
                ),
          ),
      ])),
      RiseIn(delay: RiseIn.step(2), child: _Section(title: 'By payment type', children: [
        for (final b in result.byPayType)
          _Line(
            label: b.key.label,
            sub: b.key.detail,
            leading: _TypeDisc(type: b.key),
            amount: b.amount,
            count: b.count,
            percent: result.percentOf(b.amount),
            selected: filter.payType == b.key,
            onTap: (ref) => ref.read(analyticsFilterProvider.notifier).update(
                  (f) => f.payType == b.key ? f.copyWith(clearPayType: true) : f.copyWith(payType: b.key),
                ),
          ),
      ])),
      RiseIn(delay: RiseIn.step(3), child: _Section(title: 'By account', children: [
        for (final b in result.byAccount)
          _Line(
            label: b.key.label,
            leading: _InitialsDisc(text: b.key.cash ? 'CA' : (b.key.short.length < 2 ? 'BA' : b.key.short.substring(0, 2).toUpperCase())),
            amount: b.amount,
            count: b.count,
            percent: result.percentOf(b.amount),
            selected: filter.account == b.key,
            onTap: (ref) => ref.read(analyticsFilterProvider.notifier).update(
                  (f) => f.account == b.key ? f.copyWith(clearAccount: true) : f.copyWith(account: b.key),
                ),
          ),
      ])),
      RiseIn(
        delay: RiseIn.step(4),
        child: _Section(
          title: 'Where it goes most',
          note: result.byMerchant.length >= 12 ? 'Your twelve biggest' : null,
          children: [
            for (final b in result.byMerchant)
              _Line(
                label: b.key,
                leading: _InitialsDisc(text: _initials(b.key)),
                amount: b.amount,
                count: b.count,
                percent: result.percentOf(b.amount),
                selected: filter.merchant == b.key,
                onTap: (ref) => ref.read(analyticsFilterProvider.notifier).update(
                      (f) => f.merchant == b.key ? f.copyWith(clearMerchant: true) : f.copyWith(merchant: b.key),
                    ),
              ),
          ],
        ),
      ),
      RiseIn(delay: RiseIn.step(5), child: _DayChart(days: result.byDay)),
      const SizedBox(height: 10),
      RiseIn(delay: RiseIn.step(6), child: const _OpenPayments()),
      const SizedBox(height: 18),
      RiseIn(delay: RiseIn.step(6), child: _SetAside(result: result)),
    ]);
  }

  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '??';
    if (words.length == 1) {
      return (words.first.length < 2 ? '${words.first}${words.first}' : words.first.substring(0, 2)).toUpperCase();
    }
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }
}

class _Headline extends StatelessWidget {
  const _Headline({required this.result});

  final AnalyticsResult result;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 4, Space.cardInset, 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Spent', style: t.bodySmall?.copyWith(color: c.textSecondary)),
          const SizedBox(height: 2),
          CountUpMoney(amount: result.total, style: t.displaySmall),
          const SizedBox(height: 6),
          Text(
            '${result.count} ${result.count == 1 ? 'payment' : 'payments'}'
            '${result.moneyIn > 0 ? ' · ${formatInr(result.moneyIn)} in' : ''}',
            style: t.bodyMedium?.copyWith(color: c.textSecondary),
          ),
        ]),
      ),
    );
  }
}

/// What was deliberately left out of the total, and why. A figure that
/// quietly excludes things is one nobody can check.
class _SetAside extends StatelessWidget {
  const _SetAside({required this.result});

  final AnalyticsResult result;

  @override
  Widget build(BuildContext context) {
    if (result.notCountedCount == 0) return const SizedBox.shrink();
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
      child: Text(
        '${formatInr(result.notCounted)} is not in this total. '
        '${result.notCountedCount} ${result.notCountedCount == 1 ? 'payment was' : 'payments were'} set aside: '
        'money you moved between your own accounts, and card bills whose '
        'spending was already counted when you made it.',
        style: t.bodySmall?.copyWith(color: c.textTertiary),
      ),
    );
  }
}

class _PeriodStrip extends ConsumerWidget {
  const _PeriodStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final period = ref.watch(analyticsFilterProvider).period;
    return SizedBox(
      height: 54,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 10),
        children: [
          for (final p in AnalyticsPeriod.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(p.label),
                selected: period == p,
                showCheckmark: false,
                labelStyle: TextStyle(color: period == p ? c.onInk : c.text, fontWeight: FontWeight.w600),
                selectedColor: c.ink,
                backgroundColor: c.surfaceMuted,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => ref.read(analyticsFilterProvider.notifier).update((f) => f.copyWith(period: p)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Every narrowing that is on, each removable on its own, plus one way out
/// of all of them. Filters that compose need somewhere that says what is
/// composed, or the user is left wondering why a number looks wrong.
class _ActiveFilters extends ConsumerWidget {
  const _ActiveFilters();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final f = ref.watch(analyticsFilterProvider);
    if (f.isWide) return const SizedBox.shrink();
    final cats = ref.watch(categoriesProvider);
    final n = ref.read(analyticsFilterProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 0, Space.screenPad, 12),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        if (f.category case final x?) _Chip(label: cats.byId(x).name, onClear: () => n.update((g) => g.copyWith(clearCategory: true))),
        if (f.payType case final x?) _Chip(label: x.label, onClear: () => n.update((g) => g.copyWith(clearPayType: true))),
        if (f.account case final x?) _Chip(label: x.label, onClear: () => n.update((g) => g.copyWith(clearAccount: true))),
        if (f.merchant case final x?) _Chip(label: x, onClear: () => n.update((g) => g.copyWith(clearMerchant: true))),
        if (f.activeCount > 1)
          // No height and no alignment: inside a Wrap both make the box
          // take the whole line, which put this label on a row of its own,
          // centred, looking like a heading rather than a chip.
          Pressable(
            onTap: n.clear,
            semanticLabel: 'Clear all filters',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: c.borderSubtle),
              ),
              child: Text('Clear all', style: t.bodyMedium?.copyWith(color: c.textSecondary)),
            ),
          ),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onClear});

  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Pressable(
      onTap: onClear,
      semanticLabel: 'Remove filter $label',
      child: Container(
        height: 36,
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
        decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(18)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: t.bodyMedium?.copyWith(color: c.onInk, fontWeight: FontWeight.w600)),
          const SizedBox(width: 5),
          Icon(Icons.close_rounded, size: 15, color: c.onInk),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.note});

  final String title;
  final String? note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 20, Space.screenPad, 10),
        child: Row(children: [
          Text(title, style: t.titleMedium),
          if (note != null) ...[
            const Spacer(),
            Text(note!, style: t.bodySmall?.copyWith(color: c.textTertiary)),
          ],
        ]),
      ),
      ...children,
    ]);
  }
}

/// One line of a breakdown. Tapping it narrows everything else on the
/// screen to it, and tapping it again lets it go — so exploring never
/// needs a back button.
class _Line extends ConsumerWidget {
  const _Line({
    required this.label,
    required this.amount,
    required this.count,
    required this.percent,
    required this.selected,
    required this.onTap,
    required this.leading,
    this.sub,
    this.color,
  });

  final String label;
  final String? sub;
  final Paise amount;
  final int count;
  final int percent;
  final bool selected;
  final Widget leading;

  /// The category's own chart colour, so a bar here and the arc for the same
  /// category on Insights are the same hue. Null falls back to the neutral.
  final Color? color;
  final void Function(WidgetRef ref) onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.cardInset, 0, Space.cardInset, Space.sm),
      child: Pressable(
        onTap: () => onTap(ref),
        semanticLabel: '$label, ${formatInr(amount)}, $percent%, $count '
            '${count == 1 ? 'payment' : 'payments'}${selected ? ', filtering by this' : ''}',
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.row),
            border: Border.all(color: selected ? c.brand : Colors.transparent, width: 2),
          ),
          child: Column(children: [
            Row(children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    sub ?? '$count ${count == 1 ? 'payment' : 'payments'}',
                    style: t.bodySmall?.copyWith(color: c.textTertiary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(formatInr(amount), style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                // The percent is written as well as drawn: the bar alone
                // would make share a thing only sighted users can read.
                Text(percent == 0 ? '<1%' : '$percent%', style: t.bodySmall?.copyWith(color: c.textSecondary)),
              ]),
            ]),
            const SizedBox(height: 10),
            AnimatedBar(value: percent / 100, color: color ?? (selected ? c.brand : c.neutralFill), height: 6),
          ]),
        ),
      ),
    );
  }
}

class _TypeDisc extends StatelessWidget {
  const _TypeDisc({required this.type});

  final PayType type;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final icon = switch (type) {
      PayType.upi => Icons.qr_code_rounded,
      PayType.card => Icons.credit_card_rounded,
      PayType.bank => Icons.account_balance_outlined,
      PayType.cash => Icons.payments_outlined,
      PayType.unknown => Icons.help_outline_rounded,
    };
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.surfaceMuted, shape: BoxShape.circle),
      child: Icon(icon, size: 17, color: c.text),
    );
  }
}

class _InitialsDisc extends StatelessWidget {
  const _InitialsDisc({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.surfaceMuted, shape: BoxShape.circle),
      child: Text(text, style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 11.5)),
    );
  }
}

/// Spending per day, for the stretch on screen.
class _DayChart extends StatelessWidget {
  const _DayChart({required this.days});

  final List<Breakdown<DateTime>> days;

  @override
  Widget build(BuildContext context) {
    if (days.length < 2) return const SizedBox.shrink();
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final peak = days.fold<int>(0, (a, b) => b.amount > a ? b.amount : a);
    final busiest = days.reduce((a, b) => b.amount > a.amount ? b : a);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 20, Space.screenPad, 10),
        child: Text('Day by day', style: t.titleMedium),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              label: 'Busiest day ${_label(busiest.key)}, ${formatInr(busiest.amount)}',
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 92,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final d in days)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: _Bar(fraction: peak <= 0 ? 0 : d.amount / peak),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Busiest: ${_label(busiest.key)} · ${formatInr(busiest.amount)}',
              style: t.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ]),
        ),
      ),
    ]);
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static String _label(DateTime d) => '${d.day} ${_months[d.month - 1]}';
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: fraction.clamp(0.0, 1.0)),
      duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 560),
      curve: Motion.easeOut,
      builder: (context, v, _) => Align(
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          // A day with spending always draws something: a bar that rounds
          // to nothing reads as a day with no payments, which is a lie.
          heightFactor: fraction > 0 ? (v * 0.94 + 0.06) : 0.02,
          child: Container(
            decoration: BoxDecoration(color: fraction > 0 ? c.brand : c.track, borderRadius: BorderRadius.circular(2)),
          ),
        ),
      ),
    );
  }
}

class _OpenPayments extends ConsumerWidget {
  const _OpenPayments();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final n = ref.watch(analyticsTxnsProvider).value?.length ?? 0;
    if (n == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      child: Pressable(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AnalyticsTxnsScreen())),
        semanticLabel: 'Show the $n payments behind this',
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.button)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(
              n == 1 ? 'Show the 1 payment' : 'Show all $n payments',
              style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 20, color: c.text),
          ]),
        ),
      ),
    );
  }
}
