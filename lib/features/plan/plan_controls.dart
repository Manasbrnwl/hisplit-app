import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/envelopes.dart';
import '../../core/money.dart';
import '../../core/month.dart';
import '../../data/category_providers.dart';
import '../../data/plan_providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/category_disc.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import 'envelope_sheet.dart';

Future<T?> _sheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (_) => GlassSheet(child: child),
    );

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

/// Budget a category Hisplit has not proposed one for.
///
/// Envelopes only ever appeared for categories with spending or history, so
/// a category the user had just made, or one they wanted to start limiting
/// before overspending it, had no way into the plan at all. This is the way
/// in: pick the category, then set the number in the sheet that already
/// exists for editing a limit.
Future<void> showAddLimitSheet(BuildContext context, EnvelopePlan plan) => _sheet(context, _PickCategory(plan: plan));

class _PickCategory extends ConsumerWidget {
  const _PickCategory({required this.plan});

  final EnvelopePlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final budgeted = {for (final e in plan.envelopes) e.category};
    final available = [
      for (final cat in ref.watch(categoriesProvider).active)
        if (!budgeted.contains(cat.id)) cat,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Handle(),
        const SizedBox(height: 18),
        Text(available.isEmpty ? 'Every category has a limit' : 'Set a limit', style: t.headlineSmall),
        const SizedBox(height: 4),
        Text(
          available.isEmpty
              ? 'Each of your categories is already in this month\'s plan. Tap any envelope to change its limit.'
              : 'Pick the category to budget. Hisplit proposes limits from what you actually spend, so this is for the ones it has not seen enough of yet.',
          style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 18),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, cat) in available.indexed)
                RiseIn(
                  delay: RiseIn.step(i),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: Pressable(
                      onTap: () async {
                        Navigator.of(context).pop();
                        // A limit of zero is what the sheet reads as "not set
                        // yet", so it opens with an empty field rather than a
                        // nought the user has to delete.
                        await showEnvelopeSheet(
                          context,
                          Envelope(category: cat.id, limit: 0, spent: 0, userSet: false, estimated: false),
                        );
                      },
                      semanticLabel: 'Set a limit for ${cat.name}',
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.row)),
                        child: Row(children: [
                          CategoryDisc(category: cat, size: 36),
                          const SizedBox(width: 12),
                          Expanded(child: Text(cat.name, style: t.bodyLarge)),
                          Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

/// What the user expects to come in this month.
///
/// Hisplit infers this from the credits it has seen, which is right for a
/// salary that lands on the same day every month and wrong for everyone
/// else: freelancers, people paid in cash, anyone who has just changed jobs.
/// Stating a figure here overrides the inference for this month only, and
/// the figure is still never added to what is safe to spend — it is shown
/// beside the plan, not counted in it.
Future<void> showIncomeSheet(BuildContext context, {required Paise current, required bool inferred}) =>
    _sheet(context, _IncomeSheet(current: current, inferred: inferred));

class _IncomeSheet extends ConsumerStatefulWidget {
  const _IncomeSheet({required this.current, required this.inferred});

  final Paise current;

  /// True when [current] is Hisplit's own guess rather than the user's answer.
  final bool inferred;

  @override
  ConsumerState<_IncomeSheet> createState() => _IncomeSheetState();
}

class _IncomeSheetState extends ConsumerState<_IncomeSheet> {
  late final _amount = TextEditingController(
    text: widget.current == 0 ? '' : (widget.current / 100).round().toString(),
  );
  bool _busy = false;

  Paise? get _paise {
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    return v == null || v < 0 ? null : rupees(v);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(Paise amount) async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref.read(planRepositoryProvider).setExpectedIncome(
          month: ref.read(planMonthProvider),
          amount: amount,
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final month = ref.watch(planMonthProvider);
    final amount = _paise;

    return Padding(
      padding: EdgeInsets.fromLTRB(Space.screenPad, 10, Space.screenPad, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _Handle(),
          const SizedBox(height: 18),
          Text('Money you expect', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text(
            widget.inferred && widget.current > 0
                ? 'Hisplit read ${formatInr(widget.current)} from the credits it has seen. If that is wrong for ${_label(month)}, say what you expect.'
                : 'What you expect to come in during ${_label(month)}.',
            style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'How much',
              prefixText: '₹ ',
              filled: true,
              fillColor: c.surfaceMuted,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.button), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.row)),
            child: Text(
              'This is shown beside your plan, never added to what is safe to '
              'spend. Money that has not arrived is not money you have.',
              style: t.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ),
          const SizedBox(height: 18),
          Pressable(
            onTap: amount == null || _busy ? null : () => _save(amount),
            semanticLabel: 'Save what you expect',
            child: Container(
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: amount == null || _busy ? c.borderSubtle : c.ink,
                borderRadius: BorderRadius.circular(Radii.button),
              ),
              child: Text(
                _busy ? 'Saving…' : 'Save',
                style: t.labelLarge?.copyWith(color: amount == null || _busy ? c.textSecondary : c.onInk),
              ),
            ),
          ),
          if (!widget.inferred && widget.current > 0) ...[
            const SizedBox(height: 8),
            Pressable(
              onTap: _busy ? null : () => _save(0),
              semanticLabel: 'Go back to what Hisplit reads',
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(
                    'Go back to what Hisplit reads',
                    style: t.bodyMedium?.copyWith(color: c.textSecondary),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December', //
  ];

  String _label(MonthKey m) => _months[m.month - 1];
}
