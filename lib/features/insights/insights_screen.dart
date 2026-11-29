import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/categories.dart';
import '../../core/insights.dart';
import '../../core/money.dart';
import '../../data/category_providers.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/category_disc.dart';
import '../../widgets/pressable.dart';
import '../analytics/analytics_screen.dart';
import 'daily_view.dart';

/// Where the money went: one ring, one highlighted category, tiles that
/// double as the legend and the table, and a filter per account.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  InsightsPeriod _period = InsightsPeriod.month;
  AccountRef? _account; // null: every account
  String? _picked; // a category id; null: the biggest category is highlighted
  bool _daily = false; // "Day by day" instead of "Where it went"

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cats = ref.watch(categoriesProvider);
    final now = DateTime.now();
    final from = _period.start(now);
    final prev = _period.previous(now);
    final all = ref.watch(insightsRowsProvider(_period)).value;

    final accounts = all == null ? const <AccountSlice>[] : accountsSince(all, from);
    // An account with nothing in this period drops back to "All".
    final account = accounts.any((a) => a.account == _account) ? _account : null;
    final rows = all == null ? null : (account == null ? all : all.where((r) => AccountRef.of(r) == account).toList());
    final s = rows == null ? null : InsightsSummary.compute(rows, from: from, previousFrom: prev?.$1, previousTo: prev?.$2);
    final slices = s?.slices ?? const <CategorySlice>[];
    final focus = slices.where((x) => x.category == _picked).firstOrNull ?? slices.firstOrNull;
    final percents = wholePercents([for (final x in slices) x.amount]);

    return ListView(
      padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 120),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screenPad),
          child: Row(children: [
            Expanded(child: Text('Insights', style: t.headlineMedium)),
            // Insights answers "how am I doing". Analytics answers the
            // follow-up, with the payments still attached to every figure.
            Pressable(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AnalyticsScreen())),
              semanticLabel: 'Open analytics',
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(22)),
                child: Row(children: [
                  Icon(Icons.tune_rounded, size: 17, color: c.text),
                  const SizedBox(width: 7),
                  Text('Analytics', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        InsightsModeSwitch(daily: _daily, onChanged: (v) => setState(() => _daily = v)),
        if (_daily) ...[
          const SizedBox(height: 14),
          const DailyView(),
        ] else ...[
        if (accounts.length > 1) ...[
          const SizedBox(height: 14),
          _AccountChips(
            accounts: [for (final a in accounts) a.account],
            selected: account,
            onSelect: (a) => setState(() {
              _account = a;
              _picked = null;
            }),
          ),
        ],
        const SizedBox(height: 8),
        if (s == null)
          const SizedBox(height: 360, child: Center(child: CircularProgressIndicator()))
        else ...[
          _Ring(
            slices: slices,
            colors: {
              for (final x in slices)
                x.category: cats.byId(x.category).chart(Theme.of(context).brightness == Brightness.dark),
            },
            picked: _picked != null,
            focus: focus?.category,
            label: _centerLabel(s, focus, account, cats),
            amount: _picked != null && focus != null ? focus.amount : s.total,
            sub: _centerSub(s, focus, percents.isEmpty ? 0 : percents[slices.indexOf(focus!)]),
            semantics: _semantics(s, slices, percents, account, cats),
          ),
          _PeriodTabs(
            value: _period,
            onChanged: (p) => setState(() {
              _period = p;
              _picked = null;
            }),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
            padding: const EdgeInsets.fromLTRB(Space.cardInset, 10, Space.cardInset, Space.lg),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4)))),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text('Spending categories', style: t.titleMedium),
              ),
              const SizedBox(height: 12),
              if (slices.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                  child: Text(
                    'Nothing spent ${_period.phrase}${account == null ? '' : ' from ${account.label}'}. Bank SMS and cash entries show up here.',
                    style: t.bodySmall,
                  ),
                )
              else
                _TileGrid(
                  slices: slices,
                  percents: percents,
                  focus: focus?.category,
                  onTap: (cat) => setState(() => _picked = _picked == cat ? null : cat),
                ),
              if (account == null && accounts.length > 1) ...[
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('Accounts', style: t.titleMedium),
                ),
                const SizedBox(height: 10),
                for (final a in accounts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: _AccountRow(slice: a, onTap: () => setState(() => _account = a.account)),
                  ),
              ],
              if (s.notCounted > 0) ...[
                const SizedBox(height: Space.sm),
                _NotCounted(amount: s.notCounted, count: s.notCountedCount),
              ],
            ]),
          ),
        ],
        ],
      ],
    );
  }

  String _centerLabel(InsightsSummary s, CategorySlice? focus, AccountRef? account, CategorySet cats) {
    if (_picked != null && focus != null) return cats.byId(focus.category).name;
    return account == null ? 'Spent ${_period.phrase}' : '${account.short} · ${_period.phrase}';
  }

  String _centerSub(InsightsSummary s, CategorySlice? focus, int percent) {
    if (_picked != null && focus != null) {
      return '$percent% · ${focus.count} ${focus.count == 1 ? 'payment' : 'payments'}';
    }
    final p = s.previousTotal;
    if (p == null || _period.previousPhrase == null || (p == 0 && s.total == 0)) return 'your shares only';
    final d = s.total - p;
    if (d == 0) return 'same as ${_period.previousPhrase}';
    // Paise belong on a commitment, not on a comparison: "₹26,771.72 more
    // than last month" is three syllables of noise on a glance figure.
    final rounded = (d.abs() / 100).round() * 100;
    return '${formatInr(rounded)} ${d < 0 ? 'less' : 'more'} than ${_period.previousPhrase}';
  }

  String _semantics(InsightsSummary s, List<CategorySlice> slices, List<int> percents, AccountRef? account, CategorySet cats) {
    final where = account == null ? '' : ' from ${account.label}';
    final parts = [for (var i = 0; i < slices.length; i++) '${cats.byId(slices[i].category).name} ${percents[i]}%'];
    return 'Spent ${formatInr(s.total)} ${_period.phrase}$where. ${parts.join(', ')}';
  }
}

class _AccountChips extends StatelessWidget {
  const _AccountChips({required this.accounts, required this.selected, required this.onSelect});
  final List<AccountRef> accounts;
  final AccountRef? selected;
  final ValueChanged<AccountRef?> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget chip(String label, bool on, VoidCallback onTap) => Semantics(
          selected: on,
          child: Pressable(
            onTap: onTap,
            semanticLabel: label,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? c.ink : c.surface,
                border: Border.all(color: on ? c.ink : c.borderSubtle),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(label, style: TextStyle(color: on ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 14)),
            ),
          ),
        );
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        children: [
          chip('All accounts', selected == null, () => onSelect(null)),
          for (final a in accounts) ...[
            const SizedBox(width: Space.sm),
            chip(a.label, selected == a, () => onSelect(a)),
          ],
        ],
      ),
    );
  }
}

/// The month as a ring, each category in its own colour.
///
/// The colours are the ones the user chose for their categories, so the arc
/// and the disc on the tile below it are the same colour: the ring becomes
/// a key to the list rather than a second thing to decode. Colour is never
/// the only carrier — every arc is named and numbered in the tiles, and the
/// centre states the focused one in words.
///
/// Picking a category dims the rest instead of recolouring them, so the
/// identity of each arc survives the focus.
class _Ring extends StatelessWidget {
  const _Ring({
    required this.slices,
    required this.colors,
    required this.picked,
    required this.focus,
    required this.label,
    required this.amount,
    required this.sub,
    required this.semantics,
  });
  final List<CategorySlice> slices;
  final Map<String, Color> colors;

  /// The user has chosen a category, rather than the biggest being shown.
  final bool picked;
  final String? focus;
  final String label;
  final Paise amount;
  final String sub;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final size = math.min(MediaQuery.sizeOf(context).width - 72, 300.0);
    final rest = Color.lerp(c.borderSubtle, c.textTertiary, .45)!;

    return Semantics(
      container: true,
      label: semantics,
      excludeSemantics: true,
      child: Center(
        child: SizedBox.square(
          dimension: size,
          child: TweenAnimationBuilder<double>(
            // Draws in once when the screen first appears; data changes swap instantly.
            tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Motion.easeOut,
            builder: (_, p, child) => CustomPaint(
              painter: _RingPainter(slices: slices, colors: colors, picked: picked, focus: focus, progress: p, restColor: rest, emptyColor: c.borderSubtle),
              child: child,
            ),
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(label, style: t.bodySmall, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatInr(amount), style: t.displaySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ),
                const SizedBox(height: 4),
                Text(sub, style: t.bodySmall, textAlign: TextAlign.center, maxLines: 2),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.slices,
    required this.colors,
    required this.picked,
    required this.focus,
    required this.progress,
    required this.restColor,
    required this.emptyColor,
  });
  final List<CategorySlice> slices;
  final Map<String, Color> colors;
  final bool picked;
  final String? focus;
  final double progress;
  final Color restColor;
  final Color emptyColor;

  /// How far an unfocused arc fades once a category is picked. Enough to
  /// name the chosen one, not so far that the others stop being readable.
  static const _dim = 0.32;

  static const stroke = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - stroke / 2 - 2;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: r);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      // Butt, not round. A round cap overhangs the arc by half the stroke
      // at each end, so every segment needed a 20° gap around it and any
      // category under about 6% could not be drawn at all — which is how a
      // ring of eight categories came out as two colours and a grey tail.
      ..strokeCap = StrokeCap.butt;

    final total = slices.fold<int>(0, (a, x) => a + x.amount);
    if (total == 0) {
      canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = emptyColor);
      return;
    }
    Color colourFor(String id) {
      final base = colors[id] ?? restColor;
      return picked && id != focus ? base.withValues(alpha: _dim) : base;
    }

    if (slices.length == 1) {
      // One category fills the ring, so there is no seam to leave and the
      // round cap is what keeps it from looking like a cut pipe.
      paint.strokeCap = StrokeCap.round;
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, paint..color = colourFor(slices.first.category));
      return;
    }
    // With butt caps the gap only has to be a visible seam.
    const gapPx = 6.0;
    final gap = gapPx / r;
    final sweepTotal = math.pi * 2 * progress;
    // Slices are biggest first, so the ones too thin to draw as their own
    // arc all fall at the end and gather into a single neutral tail. They
    // keep their place in the whole without any of them being painted in
    // another category's colour.
    final segments = <(double, Color)>[];
    var tail = 0.0;
    for (final x in slices) {
      final sweep = sweepTotal * x.amount / total;
      final drawable = sweep >= gap * 1.8 || x.category == focus;
      if (drawable) {
        segments.add((sweep, colourFor(x.category)));
      } else {
        tail += sweep;
      }
    }
    if (tail > 0) segments.add((tail, restColor));

    var angle = -math.pi / 2;
    for (final (sweep, colour) in segments) {
      if (sweep > gap) {
        paint.color = colour;
        canvas.drawArc(rect, angle + gap / 2, sweep - gap, false, paint);
      }
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.focus != focus ||
      old.picked != picked ||
      old.slices != slices ||
      old.colors != colors ||
      old.restColor != restColor;
}

class _PeriodTabs extends StatelessWidget {
  const _PeriodTabs({required this.value, required this.onChanged});
  final InsightsPeriod value;
  final ValueChanged<InsightsPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (final p in InsightsPeriod.values)
        Semantics(
          selected: p == value,
          child: Pressable(
            onTap: () => onChanged(p),
            semanticLabel: p.label,
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              child: Text(p.label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p == value ? c.text : c.textSecondary)),
            ),
          ),
        ),
    ]);
  }
}

class _TileGrid extends ConsumerWidget {
  const _TileGrid({required this.slices, required this.percents, required this.focus, required this.onTap});
  final List<CategorySlice> slices;
  final List<int> percents;
  final String? focus;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cats = ref.watch(categoriesProvider);
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - Space.sm) / 2;
      return Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
        for (var i = 0; i < slices.length; i++)
          SizedBox(
            width: w,
            child: Semantics(
              selected: slices[i].category == focus,
              child: Pressable(
                onTap: () => onTap(slices[i].category),
                semanticLabel: '${cats.byId(slices[i].category).name}, ${formatInr(slices[i].amount)}, ${percents[i]}%',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  constraints: const BoxConstraints(minHeight: 120),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.tile - 2),
                    border: Border.all(color: slices[i].category == focus ? c.brand : Colors.transparent, width: 2),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: Text(formatInr(slices[i].amount),
                            style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
                      ),
                      Text(percents[i] == 0 ? '<1%' : '${percents[i]}%', style: t.bodyMedium?.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600)),
                    ]),
                    const SizedBox(height: 2),
                    Text(cats.byId(slices[i].category).name, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 16),
                    CategoryDisc(category: cats.byId(slices[i].category), size: 34),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.slice, required this.onTap});
  final AccountSlice slice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final a = slice.account;
    final sub = [
      '${slice.count} ${slice.count == 1 ? 'entry' : 'entries'}',
      if (slice.moneyIn > 0) '${formatInr(slice.moneyIn)} in',
    ].join(' · ');
    return Pressable(
      onTap: onTap,
      semanticLabel: '${a.label}, spent ${formatInr(slice.spent)}, $sub',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.row)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
            child: a.cash
                ? Icon(Icons.payments_outlined, size: 19, color: c.textSecondary)
                : Text(_initials(a.bank), style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.label, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(sub, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          Text(formatInr(slice.spent), style: t.bodyLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          Icon(Icons.chevron_right_rounded, color: c.textTertiary),
        ]),
      ),
    );
  }

  static String _initials(String? bank) {
    if (bank == null) return 'BK';
    final words = bank.split(' ').where((w) => w.isNotEmpty).toList();
    return (words.length > 1 ? words[0][0] + words[1][0] : bank.substring(0, math.min(2, bank.length))).toUpperCase();
  }
}

class _NotCounted extends StatelessWidget {
  const _NotCounted({required this.amount, required this.count});
  final Paise amount;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(border: Border.all(color: c.borderSubtle), borderRadius: BorderRadius.circular(Radii.tile - 2)),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: c.surfaceMuted, shape: BoxShape.circle),
          child: Icon(Icons.swap_horiz_rounded, size: 17, color: c.textSecondary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '${formatInr(amount)} not counted. ', style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
              TextSpan(
                text: '$count self-${count == 1 ? 'transfer or card-bill payment is' : 'transfers and card-bill payments are'} '
                    'set aside so nothing is counted twice. Split bills count only your share.',
              ),
            ]),
            style: t.bodySmall,
          ),
        ),
      ]),
    );
  }
}
