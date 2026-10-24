import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/daily_stats.dart';
import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/pressable.dart';

/// Rows for the last [days] days, today included.
final dailyRowsProvider = StreamProvider.family<List<Txn>, int>((ref, days) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return ref.watch(ledgerRepositoryProvider).watchRange(DateTime(today.year, today.month, today.day - (days - 1)), DateTime(today.year, today.month, today.day + 1));
});

/// Day-by-day spending against the daily budget.
class DailyView extends ConsumerStatefulWidget {
  const DailyView({super.key});
  @override
  ConsumerState<DailyView> createState() => _DailyViewState();
}

class _DailyViewState extends ConsumerState<DailyView> {
  int _days = 30;
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final rows = ref.watch(dailyRowsProvider(_days)).value;
    final budget = ref.watch(settingsProvider).value?.dailyBudget;
    if (rows == null || budget == null) return const SizedBox(height: 360, child: Center(child: CircularProgressIndicator()));
    final s = DailyStats.compute(rows, days: _days, budget: budget);
    final sel = _selected != null && _selected! < s.days.length ? s.days[_selected!] : null;
    final day = DateFormat('EEE, d MMM');

    final avgVsBudget = s.average - budget;
    final weekdayNames = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];
    final topWd = s.byWeekday.indexOf(s.byWeekday.reduce(math.max));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Range
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        child: Wrap(spacing: 8, children: [
          for (final d in const [7, 30, 90])
            ChoiceChip(
              label: Text('$d days'),
              selected: _days == d,
              showCheckmark: false,
              labelStyle: TextStyle(color: _days == d ? c.onInk : c.text, fontWeight: FontWeight.w600),
              selectedColor: c.ink,
              backgroundColor: c.surface,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => setState(() {
                _days = d;
                _selected = null;
              }),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      // Chart card
      Container(
        margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
            liveRegion: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sel == null ? 'Spent in $_days days' : day.format(sel.day), style: t.bodySmall),
              const SizedBox(height: 2),
              Text(formatInr(sel?.amount ?? s.total), style: t.displaySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(height: 2),
              Text(
                sel == null
                    ? 'Tap a day to see it'
                    : sel.count == 0
                        ? 'No spending'
                        : '${sel.count} ${sel.count == 1 ? 'payment' : 'payments'} · ${sel.amount > budget ? '${formatInr(sel.amount - budget)} over' : '${formatInr(budget - sel.amount)} under'} budget',
                style: t.bodySmall,
              ),
            ]),
          ),
          const SizedBox(height: 18),
          _Chart(
            days: s.days,
            budget: budget,
            selected: _selected,
            onSelect: (i) {
              if (i != _selected) HapticFeedback.selectionClick();
              setState(() => _selected = i);
            },
          ),
          const SizedBox(height: 8),
          Row(children: [
            Text(DateFormat('d MMM').format(s.days.first.day), style: t.bodySmall?.copyWith(fontSize: 12)),
            const Spacer(),
            Text('Today', style: t.bodySmall?.copyWith(fontSize: 12)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 16, runSpacing: 6, children: [
            _Legend(color: c.brand, label: 'Within budget'),
            _Legend(color: c.bad, label: 'Over budget'),
            _Legend(color: c.textTertiary, label: 'Budget ${formatInr(budget)}', dashed: true),
          ]),
        ]),
      ),
      const SizedBox(height: Space.sm),
      // Stats
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        child: LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - Space.sm) / 2;
          return Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
            _Stat(
              width: w,
              label: 'Average a day',
              value: formatInr(s.average),
              note: avgVsBudget > 0 ? '${formatInr(avgVsBudget)} over budget' : '${formatInr(-avgVsBudget)} under budget',
              noteColor: avgVsBudget > 0 ? c.bad : c.good,
            ),
            _Stat(
              width: w,
              label: 'Highest day',
              value: s.highest == null ? '—' : formatInr(s.highest!.amount),
              note: s.highest == null ? 'Nothing spent' : day.format(s.highest!.day),
            ),
            _Stat(width: w, label: 'Under budget', value: '${s.underBudget} of $_days', note: 'days at or under ${formatInr(budget)}'),
            _Stat(width: w, label: 'No-spend days', value: '${s.noSpend}', note: s.noSpend == 1 ? 'day with nothing spent' : 'days with nothing spent'),
          ]);
        }),
      ),
      const SizedBox(height: Space.sm),
      // Weekday pattern
      Container(
        margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('By day of the week', style: t.titleMedium),
          const SizedBox(height: 2),
          Text(s.total == 0 ? 'Nothing spent in this period.' : 'You spend the most on ${weekdayNames[topWd]}.', style: t.bodySmall),
          const SizedBox(height: 16),
          _Weekdays(values: s.byWeekday, top: s.total == 0 ? -1 : topWd),
        ]),
      ),
    ]);
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.dashed = false});
  final Color color;
  final String label;
  final bool dashed;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        dashed
            ? SizedBox(width: 14, height: 2, child: Row(children: [Container(width: 5, color: color), const SizedBox(width: 4), Container(width: 5, color: color)]))
            : Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 12)),
      ]);
}

class _Stat extends StatelessWidget {
  const _Stat({required this.width, required this.label, required this.value, required this.note, this.noteColor});
  final double width;
  final String label;
  final String value;
  final String note;
  final Color? noteColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      width: width,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.tile)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: t.bodySmall),
        const SizedBox(height: 4),
        Text(value, style: t.titleMedium?.copyWith(fontSize: 20, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 2),
        Text(note, style: t.bodySmall?.copyWith(fontSize: 12, color: noteColor), maxLines: 2),
      ]),
    );
  }
}

/// Bars for each day; tap or drag to read one. Values are labelled in the
/// header above, so the chart itself stays quiet.
class _Chart extends StatelessWidget {
  const _Chart({required this.days, required this.budget, required this.selected, required this.onSelect});
  final List<DaySpend> days;
  final Paise budget;
  final int? selected;
  final ValueChanged<int?> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(builder: (context, box) {
      int? indexAt(double x) => days.isEmpty ? null : (x / box.maxWidth * days.length).floor().clamp(0, days.length - 1);
      return Semantics(
        label: 'Daily spending chart. Drag across to hear each day.',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final i = indexAt(d.localPosition.dx);
            onSelect(i == selected ? null : i);
          },
          onHorizontalDragUpdate: (d) => onSelect(indexAt(d.localPosition.dx)),
          child: SizedBox(
            height: 180,
            width: double.infinity,
            child: CustomPaint(
              painter: _BarsPainter(
                days: days,
                budget: budget,
                selected: selected,
                under: c.brand,
                over: c.bad,
                guide: c.textTertiary,
                today: c.text,
                surface: c.surface,
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({required this.days, required this.budget, required this.selected, required this.under, required this.over, required this.guide, required this.today, required this.surface});
  final List<DaySpend> days;
  final Paise budget;
  final int? selected;
  final Color under, over, guide, today, surface;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    // Scale to everyday spending: one big purchase would otherwise flatten every
    // other bar. Taller days are drawn to the top with a break mark.
    final spent = days.map((d) => d.amount).where((v) => v > 0).toList()..sort();
    final typical = spent.isEmpty ? 0 : spent[(spent.length * 0.8).floor().clamp(0, spent.length - 1)];
    final maxV = math.max(budget * 1.6, typical * 1.5).toDouble();
    double y(num v) => size.height - (v / maxV) * size.height;
    final slot = size.width / days.length;
    final gap = days.length > 45 ? 1.0 : 2.0; // a 2px surface gap between bars
    final w = math.max(1.5, slot - gap);

    // Baseline
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), Paint()..color = guide.withValues(alpha: .4)..strokeWidth = 1);

    for (var i = 0; i < days.length; i++) {
      final v = days[i].amount;
      if (v <= 0) continue;
      final isOver = v > budget;
      var color = isOver ? over : under;
      if (selected != null && selected != i) color = color.withValues(alpha: .35);
      final clipped = v > maxV;
      final top = clipped ? 0.0 : y(v);
      final r = math.min(4.0, w / 2);
      final x0 = i * slot + gap / 2;
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(x0, top, w, size.height - top), topLeft: Radius.circular(r), topRight: Radius.circular(r)),
        Paint()..color = color,
      );
      if (clipped) {
        // Two slanted cuts near the top: "this bar goes higher".
        final cut = Paint()
          ..color = surface
          ..strokeWidth = 2;
        for (final dy in [10.0, 15.0]) {
          canvas.drawLine(Offset(x0 - 1, dy + 3), Offset(x0 + w + 1, dy - 3), cut);
        }
      }
    }

    // Budget reference: dashed.
    final by = y(budget);
    final dash = Paint()
      ..color = guide
      ..strokeWidth = 1.5;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, by), Offset(math.min(x + 4, size.width), by), dash);
    }

    // Today marker under the last bar.
    final last = (days.length - 1) * slot + slot / 2;
    canvas.drawCircle(Offset(last, size.height + 0.5), 2.5, Paint()..color = today);
  }

  @override
  bool shouldRepaint(_BarsPainter o) => o.days != days || o.selected != selected || o.budget != budget || o.under != under;
}

class _Weekdays extends StatelessWidget {
  const _Weekdays({required this.values, required this.top});
  final List<Paise> values;
  final int top;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final maxV = values.reduce(math.max);
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return SizedBox(
      height: 120,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Semantics(
              label: '${['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][i]}, average ${formatInr(values[i])}',
              excludeSemantics: true,
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (i == top) Text(formatInr(values[i]), style: t.bodySmall?.copyWith(fontSize: 11, color: c.text, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Container(
                  height: maxV == 0 ? 3 : math.max(3, 70 * values[i] / maxV),
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: i == top ? c.brand : c.textTertiary.withValues(alpha: .45),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(labels[i], style: t.bodySmall?.copyWith(fontSize: 12, fontWeight: i == top ? FontWeight.w700 : FontWeight.w400)),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// "Where it went" / "Day by day" switch at the top of Insights.
class InsightsModeSwitch extends StatelessWidget {
  const InsightsModeSwitch({super.key, required this.daily, required this.onChanged});
  final bool daily;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.cardInset),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        for (final (label, value) in const [('Where it went', false), ('Day by day', true)])
          Expanded(
            child: Semantics(
              selected: daily == value,
              child: Pressable(
                onTap: () => onChanged(value),
                semanticLabel: label,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: daily == value ? c.ink : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                  child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: daily == value ? c.onInk : c.textSecondary)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
