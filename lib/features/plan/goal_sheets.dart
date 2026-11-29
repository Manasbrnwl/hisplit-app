import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/goals.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../data/plan_providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _monthLabel(MonthKey m) => '${_months[m.month - 1]} ${m.year}';

/// A goal and where it stands. Never scolds: a goal that has slipped is
/// restated with its new honest date.
class GoalTile extends StatelessWidget {
  const GoalTile({super.key, required this.goal});
  final GoalProgress goal;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;

    final (tint, note) = goal.done
        ? (c.good, 'Done — ${formatInr(goal.target)} put aside')
        : goal.overdue
            ? (c.warn, '${formatInr(goal.remaining)} short of ${_monthLabel(goal.dueMonth)}')
            : goal.onTrack
                ? (c.good, 'On track · ${formatInr(goal.owedThisMonth)} left this month')
                : (c.warn, '${formatInr(goal.owedThisMonth)} to go this month');

    return Pressable(
      onTap: () => showGoalSheet(context, goal),
      semanticLabel: '${goal.name}, ${formatInr(goal.saved)} of ${formatInr(goal.target)}. $note',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.row)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(goal.name, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Text('${formatInr(goal.saved)} / ${formatInr(goal.target)}', style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 13)),
          ]),
          const SizedBox(height: 10),
          AnimatedBar(value: goal.progress, color: tint),
          const SizedBox(height: 8),
          Text(note, style: t.bodySmall?.copyWith(color: c.textSecondary)),
        ]),
      ),
    );
  }
}

Future<T?> _sheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (sheet) => GlassSheet(child: Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom), child: child)),
    );

Future<void> showAddGoalSheet(BuildContext context) => _sheet(context, const _GoalForm());

/// Changing a goal after it exists.
///
/// A goal made three months ago with a guessed figure is the normal case,
/// not the exception: the bike turned out to cost more, the deadline moved.
/// Without this the only way to correct one was to delete it, which also
/// threw away everything already put towards it.
Future<void> showEditGoalSheet(BuildContext context, GoalProgress goal) => _sheet(context, _GoalForm(existing: goal));

Future<void> showGoalSheet(BuildContext context, GoalProgress goal) => _sheet(context, _GoalDetail(goal: goal));

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(color: context.colors.borderSubtle, borderRadius: BorderRadius.circular(4)),
        ),
      );
}

class _GoalForm extends ConsumerStatefulWidget {
  const _GoalForm({this.existing});

  /// Null when adding.
  final GoalProgress? existing;

  @override
  ConsumerState<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends ConsumerState<_GoalForm> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _amount = TextEditingController(
    text: widget.existing == null ? '' : (widget.existing!.target / 100).round().toString(),
  );
  late MonthKey _due = widget.existing?.dueMonth ?? MonthKey.of(DateTime.now()).next.next.next;
  bool _saving = false;

  bool get _isNew => widget.existing == null;

  Paise? get _paise {
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    return v == null || v <= 0 ? null : rupees(v);
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final target = _paise;
    if (target == null || _name.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    // The last day of the chosen month: a goal is met any time that month.
    final due = _due.end.subtract(const Duration(days: 1));
    final repo = ref.read(planRepositoryProvider);
    if (_isNew) {
      await repo.addGoal(name: _name.text, target: target, targetDate: due);
    } else {
      // Deposits are rows of their own and are not touched: lowering the
      // target can only ever mean the goal is nearer, never that money
      // already set aside disappeared.
      await repo.updateGoal(id: widget.existing!.id, name: _name.text.trim(), target: target, targetDate: due);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final target = _paise;
    final months = MonthKey.of(DateTime.now()).monthsTo(_due) + 1;
    final perMonth = target == null ? null : (target + months - 1) ~/ months;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Handle(),
        const SizedBox(height: 18),
        Text(_isNew ? 'New goal' : 'Edit goal', style: t.headlineSmall),
        const SizedBox(height: 4),
        Text(
          _isNew
              ? 'Hisplit holds this back in the plan so it stops showing as spendable. Your money stays where it is.'
              : 'Everything already put towards it is kept. Only what is left to find changes.',
          style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _name,
          autofocus: _isNew,
          textCapitalization: TextCapitalization.sentences,
          decoration: _field(context, 'What for', hint: 'Bike fund'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          onChanged: (_) => setState(() {}),
          decoration: _field(context, 'How much', hint: '40000'),
        ),
        const SizedBox(height: 14),
        Text('By when', style: t.bodySmall?.copyWith(color: c.textSecondary)),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              // A goal whose date has already passed still has to show its
              // own month as the selected one, or editing it would silently
              // push the deadline forward.
              for (final m in _months)
                Builder(builder: (context) {
                  final on = m == _due;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Pressable(
                      onTap: () => setState(() => _due = m),
                      semanticLabel: _monthLabel(m),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: on ? c.ink : c.surfaceMuted,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _monthLabel(m),
                          style: TextStyle(color: on ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
          child: Text(
            perMonth == null
                ? 'Pick an amount to see what it costs a month.'
                : '${formatInr(perMonth)} a month for $months ${months == 1 ? 'month' : 'months'}.',
            key: ValueKey(perMonth),
            style: t.bodyMedium?.copyWith(color: c.text, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 18),
        InkButton(label: _saving ? 'Saving…' : (_isNew ? 'Add the goal' : 'Save changes'), onTap: _save),
      ]),
    );
  }

  List<MonthKey> get _months {
    final out = <MonthKey>[];
    var m = MonthKey.of(DateTime.now());
    if (_due.compareTo(m) < 0) out.add(_due); // a deadline already behind us
    for (var i = 1; i <= 24; i++) {
      m = m.next;
      out.add(m);
    }
    return out;
  }
}

class _GoalDetail extends ConsumerStatefulWidget {
  const _GoalDetail({required this.goal});
  final GoalProgress goal;

  @override
  ConsumerState<_GoalDetail> createState() => _GoalDetailState();
}

class _GoalDetailState extends ConsumerState<_GoalDetail> {
  final _amount = TextEditingController();
  bool _busy = false;

  Paise? get _paise {
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    return v == null || v <= 0 ? null : rupees(v);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final amount = _paise;
    if (amount == null || _busy) return;
    setState(() => _busy = true);
    await ref.read(planRepositoryProvider).deposit(goalId: widget.goal.id, amount: amount);
    if (mounted) Navigator.of(context).pop();
  }

  /// "Use this money" — the goal gives it back without a warning. Hisplit
  /// never moved it, so there is nothing to undo and nothing to feel bad
  /// about; the honest new date is the only consequence worth stating.
  Future<void> _useIt() async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref.read(planRepositoryProvider).withdraw(goalId: widget.goal.id, amount: widget.goal.savedThisMonth);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final g = widget.goal;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Handle(),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: Text(g.name, style: t.headlineSmall)),
          const SizedBox(width: 12),
          Pressable(
            onTap: () async {
              Navigator.of(context).pop();
              await showEditGoalSheet(context, g);
            },
            semanticLabel: 'Edit ${g.name}',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Text('Edit', style: t.bodyMedium?.copyWith(color: c.brand, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
          g.done
              ? 'Met in full.'
              : '${formatInr(g.remaining)} to go · ${formatInr(g.perMonth)} a month until ${_monthLabel(g.dueMonth)}',
          style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 16),
        AnimatedBar(value: g.progress, color: g.done || g.onTrack ? c.good : c.warn, height: 10),
        if (!g.done) ...[
          const SizedBox(height: 20),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => setState(() {}),
            decoration: _field(context, 'Put aside', hint: (g.owedThisMonth / 100).round().toString()),
          ),
          const SizedBox(height: 14),
          InkButton(label: _busy ? 'Saving…' : 'Add to this goal', onTap: _add),
          if (g.savedThisMonth > 0) ...[
            const SizedBox(height: 8),
            Pressable(
              onTap: _useIt,
              semanticLabel: 'Use this money instead',
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Text(
                    'Use this month\'s ${formatInr(g.savedThisMonth)} instead',
                    style: t.bodyMedium?.copyWith(color: c.textSecondary),
                  ),
                ),
              ),
            ),
          ],
        ],
        const SizedBox(height: 8),
        Pressable(
          onTap: () async {
            await ref.read(planRepositoryProvider).deleteGoal(g.id);
            if (context.mounted) Navigator.of(context).pop();
          },
          semanticLabel: 'Remove this goal',
          child: SizedBox(
            height: 44,
            child: Center(child: Text('Remove this goal', style: t.bodySmall?.copyWith(color: c.textTertiary))),
          ),
        ),
      ]),
    );
  }
}

InputDecoration _field(BuildContext context, String label, {String? hint}) {
  final c = context.colors;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: c.surfaceMuted,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
  );
}
